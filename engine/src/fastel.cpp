#include "fastel.h"
#include "gguf_probe.h"
#include "edge0_runtime.h"

#include "llama.h"
#include "ggml-backend.h"
#include "ggml-cpu.h"

#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#if defined(_WIN32)
#  define WIN32_LEAN_AND_MEAN
#  define NOMINMAX
#  include <windows.h>
#  include <psapi.h>
#elif defined(__linux__) || defined(__ANDROID__)
#  include <sys/statvfs.h>
#  include <unistd.h>
#  if defined(__ANDROID__)
#    include <android/api-level.h>
#  endif
#elif defined(__APPLE__)
#  include <sys/statvfs.h>
#  include <unistd.h>
#endif

namespace {

constexpr size_t MB = 1024ull * 1024ull;

size_t available_ram_bytes() {
#if defined(_WIN32)
    MEMORYSTATUSEX st{};
    st.dwLength = sizeof(st);
    if (GlobalMemoryStatusEx(&st)) return static_cast<size_t>(st.ullAvailPhys);
    return 4ull * 1024 * MB;
#elif defined(__linux__) || defined(__ANDROID__)
    FILE * f = fopen("/proc/meminfo", "r");
    if (!f) return 4ull * 1024 * MB;
    char line[256];
    size_t avail_kb = 0;
    while (fgets(line, sizeof(line), f)) {
        if (sscanf(line, "MemAvailable: %zu kB", &avail_kb) == 1) break;
    }
    fclose(f);
    if (avail_kb == 0) return 4ull * 1024 * MB;
    return avail_kb * 1024ull;
#else
    return 4ull * 1024 * MB;
#endif
}

size_t total_ram_bytes() {
#if defined(_WIN32)
    MEMORYSTATUSEX st{};
    st.dwLength = sizeof(st);
    if (GlobalMemoryStatusEx(&st)) return static_cast<size_t>(st.ullTotalPhys);
    return 0;
#elif defined(__linux__) || defined(__ANDROID__) || defined(__APPLE__)
    FILE * f = fopen("/proc/meminfo", "r");
    if (!f) return 0;
    char line[256];
    size_t total_kb = 0;
    while (fgets(line, sizeof(line), f)) {
        if (sscanf(line, "MemTotal: %zu kB", &total_kb) == 1) break;
    }
    fclose(f);
    return total_kb * 1024ull;
#else
    return 0;
#endif
}

// How much RAM the engine may actually use.
//
// `ullAvailPhys` / `MemAvailable` exclude the page cache and standby pages,
// which the OS hands back on demand, so budgeting on the free number alone
// rejects models that would fit perfectly well (a 100 MB model was refused on
// a 16 GB machine that happened to be busy). We therefore assume a quarter of
// physical memory is reclaimable, cap the result at 65 % of RAM and never go
// below an eighth of it.
size_t memory_budget_bytes() {
    const size_t total = total_ram_bytes();
    const size_t avail = available_ram_bytes();
    if (total == 0) {
        return static_cast<size_t>(static_cast<double>(avail) * 0.70);
    }
    size_t budget = static_cast<size_t>(static_cast<double>(total) * 0.65);
    const size_t reclaim = static_cast<size_t>(static_cast<double>(total) * 0.25);
    const size_t live = avail + reclaim;
    if (live < budget) budget = live;
    const size_t floor_budget = total / 8;
    if (budget < floor_budget) budget = floor_budget;
    return budget;
}

// Working set the engine reserves for activations, logits and scratch space.
size_t compute_reserve_bytes() {
    const size_t total = total_ram_bytes();
    if (total == 0) return 384ull * MB;
    return std::min<size_t>(
        384ull * MB, std::max<size_t>(64ull * MB, total / 32));
}

#if defined(__ANDROID__)
int32_t android_sdk_int() {
    // NDK-provided, accurate for the running device (not just minSdk).
    const int level = android_get_device_api_level();
    if (level > 0) return level;
    return 0;
}
#endif

size_t current_rss_bytes() {
#if defined(_WIN32)
    PROCESS_MEMORY_COUNTERS pmc{};
    if (GetProcessMemoryInfo(GetCurrentProcess(), &pmc, sizeof(pmc))) {
        return static_cast<size_t>(pmc.WorkingSetSize);
    }
    return 0;
#elif defined(__linux__) || defined(__ANDROID__)
    FILE * f = fopen("/proc/self/statm", "r");
    if (!f) return 0;
    unsigned long size = 0, resident = 0;
    if (fscanf(f, "%lu %lu", &size, &resident) != 2) resident = 0;
    fclose(f);
    const long page = sysconf(_SC_PAGESIZE);
    return static_cast<size_t>(resident) * static_cast<size_t>(page > 0 ? page : 4096);
#else
    return 0;
#endif
}

double kv_bytes_per_element(int kv_type) {
    switch (kv_type) {
        case FASTEL_KV_Q8_0: return 34.0 / 32.0;
        case FASTEL_KV_Q4_0: return 18.0 / 32.0;
        default:             return 2.0;
    }
}

enum ggml_type kv_ggml_type(int kv_type) {
    switch (kv_type) {
        case FASTEL_KV_Q8_0: return GGML_TYPE_Q8_0;
        case FASTEL_KV_Q4_0: return GGML_TYPE_Q4_0;
        default:             return GGML_TYPE_F16;
    }
}

int resolve_kv_type(int kv_type) {
    return (kv_type >= FASTEL_KV_F16 && kv_type <= FASTEL_KV_Q4_0)
        ? kv_type : static_cast<int>(FASTEL_KV_F16);
}

size_t free_gpu_vram_bytes() {
    size_t sum = 0;
    for (size_t i = 0; i < ggml_backend_dev_count(); ++i) {
        ggml_backend_dev_t dev = ggml_backend_dev_get(i);
        if (dev && ggml_backend_dev_type(dev) == GGML_BACKEND_DEVICE_TYPE_GPU) {
            size_t free_b = 0, total_b = 0;
            ggml_backend_dev_memory(dev, &free_b, &total_b);
            sum += free_b;
        }
    }
    return sum;
}

// Draft-less self-speculative lookup (n-gram prompt lookup): finds the most
// recent earlier occurrence of the trailing n-gram (trying n = 4, 3, 2) and
// returns the tokens that followed it.
void ngram_draft_tokens(const std::vector<llama_token> & kv,
                        llama_token next_tok,
                        int32_t m_max,
                        std::vector<llama_token> & out) {
    out.clear();
    if (m_max <= 0) return;
    for (size_t n = 6; n >= 3; --n) {
        if (kv.size() <= n + 1) continue;
        std::array<llama_token, 8> pat{};
        for (size_t k = 0; k < n - 1; ++k) {
            pat[k] = kv[kv.size() - (n - 1) + k];
        }
        pat[n - 1] = next_tok;

        for (int64_t j = static_cast<int64_t>(kv.size()) - static_cast<int64_t>(n) - 1; j >= 0; --j) {
            bool match = true;
            for (size_t k = 0; k < n; ++k) {
                const llama_token t = (k == n - 1) ? next_tok : pat[k];
                if (kv[static_cast<size_t>(j) + k] != t) { match = false; break; }
            }
            if (!match) continue;
            const size_t start = static_cast<size_t>(j) + n;
            const size_t copy = std::min(static_cast<size_t>(m_max), kv.size() - start);
            for (size_t k = 0; k < copy; ++k) out.push_back(kv[start + k]);
            return;
        }
    }
}

// KV-cache bytes for a context size. Uses the per-layer KV-head total parsed
// from GGUF metadata so hybrid models (bailingmoe3 / Edge0-8B) are not charged
// for KV heads on their linear-attention layers.
size_t kv_cache_bytes(const fastel::GgufInfo & g, int32_t ctx, int kv_type) {
    const int32_t head_dim = (g.n_head > 0 && g.n_embd > 0) ? (g.n_embd / g.n_head) : 128;
    const int32_t kv_heads_total = g.n_kv_heads_total > 0
        ? g.n_kv_heads_total
        : g.n_layer * std::max(1, g.n_head_kv);
    const double bytes = static_cast<double>(std::max(0, kv_heads_total)) *
                         std::max(0, ctx) * std::max(1, head_dim) * 2.0 *
                         kv_bytes_per_element(kv_type);
    return static_cast<size_t>(bytes);
}

std::string lowercase_ascii(std::string s) {
    for (char & c : s) {
        if (c >= 'A' && c <= 'Z') c = static_cast<char>(c - 'A' + 'a');
    }
    return s;
}

// True when a GPU backend (Vulkan/CUDA/Metal) is compiled in and has at least
// one device. In CPU-only builds this is always false.
bool has_gpu_device() {
    for (size_t i = 0; i < ggml_backend_dev_count(); ++i) {
        ggml_backend_dev_t dev = ggml_backend_dev_get(i);
        if (dev && ggml_backend_dev_type(dev) == GGML_BACKEND_DEVICE_TYPE_GPU) {
            return true;
        }
    }
    return false;
}

int32_t resolve_gpu_layers(int32_t requested) {
    if (requested >= 0) return requested;
    return has_gpu_device() ? 999 : 0;
}

bool is_valid_utf8_prefix(const std::string & s, size_t * valid) {
    size_t i = 0;
    while (i < s.size()) {
        const unsigned char c = static_cast<unsigned char>(s[i]);
        size_t need = 0;
        if (c < 0x80) need = 0;
        else if ((c & 0xE0) == 0xC0) need = 1;
        else if ((c & 0xF0) == 0xE0) need = 2;
        else if ((c & 0xF8) == 0xF0) need = 3;
        else { *valid = i; return false; }

        if (i + need >= s.size()) { *valid = i; return false; }
        for (size_t k = 1; k <= need; ++k) {
            if ((static_cast<unsigned char>(s[i + k]) & 0xC0) != 0x80) {
                *valid = i;
                return false;
            }
        }
        i += need + 1;
    }
    *valid = i;
    return true;
}

int32_t utf8_chunk(const std::string & piece, char * out, int32_t out_len) {
    int32_t n = static_cast<int32_t>(piece.size());
    if (n > out_len) n = out_len;
    memcpy(out, piece.data(), static_cast<size_t>(n));
    return n;
}

} // namespace

struct fastel_engine {
    fastel_config cfg{};
    fastel_model_info info{};

    llama_model * model = nullptr;
    llama_context * ctx = nullptr;
    const llama_vocab * vocab = nullptr;

    std::atomic<bool> cancel{false};
    std::string last_error;
    std::string chat_template;

    std::vector<std::string> patterns;
    std::vector<llama_model_tensor_buft_override> overrides;

    fastel_log_cb log_cb = nullptr;
    void * log_user = nullptr;

    // telemetry
    size_t hot_bytes = 0;
    size_t hot_experts = 0;
    size_t hot_hits = 0;
    size_t hot_misses = 0;
    size_t flash_read_bytes = 0;
    size_t rss_peak = 0;

    // Edge0 working-set cap currently applied to this process.
    size_t ws_limit_bytes = 0;

    // Multi-turn KV prefix reuse: tokens currently present in the KV cache.
    std::vector<llama_token> prev_tokens;

    // Last-chat timing metrics, consumed by fastel_benchmark.
    double last_prefill_seconds = 0.0;
    double last_first_token_seconds = 0.0;
    double last_decode_seconds = 0.0;
    double last_decode_tps_exact = 0.0;
    size_t moe_cache_bytes = 0;
    int32_t last_spec_checked = 0;
    int32_t last_spec_accepted = 0;
    int32_t last_prompt_tokens = 0;
    int32_t last_computed_tokens = 0;
    int32_t last_generated_tokens = 0;

    // Optional lossless draft model for speculative decoding.
    llama_model * draft_model = nullptr;
    llama_context * draft_ctx = nullptr;
    const llama_vocab * draft_vocab = nullptr;
    int32_t draft_max_tokens = 0;
    std::vector<llama_token> draft_prev_tokens;

    // In-memory KV prefix snapshots (LocalMaxxer starts.bin/opening.bin analogue).
    // Restored only when token IDs match a prompt prefix, so output is lossless.
    struct KvSnap {
        std::vector<llama_token> tokens;
        std::vector<uint8_t> state;
        uint64_t stamp = 0;
    };
    std::vector<KvSnap> kv_snaps;
    uint64_t kv_snap_clock = 0;
};

namespace {

void free_draft(fastel_engine * e) {
    if (e->draft_ctx) {
        llama_free(e->draft_ctx);
        e->draft_ctx = nullptr;
    }
    if (e->draft_model) {
        llama_model_free(e->draft_model);
        e->draft_model = nullptr;
    }
    e->draft_vocab = nullptr;
    e->draft_max_tokens = 0;
    e->draft_prev_tokens.clear();
}

void kv_snap_store(fastel_engine * e, const std::vector<llama_token> & toks) {
    if (!e || !e->ctx || !e->cfg.reuse_cache) return;
    if (std::getenv("FASTEL_DISABLE_KV_SNAP") != nullptr) return;
#if defined(__ANDROID__)
    const size_t max_count = 3;
    const size_t max_total = 64ull * 1024 * 1024;
    const size_t max_tokens = 768;
    const size_t max_one = 48ull * 1024 * 1024;
#else
    const size_t max_count = 4;
    const size_t max_total = 320ull * 1024 * 1024;
    const size_t max_tokens = 1750;
    const size_t max_one = 256ull * 1024 * 1024;
#endif
    if (toks.size() < 24 || toks.size() > max_tokens) return;
    for (auto & s : e->kv_snaps) {
        if (s.tokens == toks) {
            s.stamp = ++e->kv_snap_clock;
            return;
        }
    }
    const size_t sz = llama_state_seq_get_size(e->ctx, 0);
    if (sz == 0 || sz > max_one) return;
    std::vector<uint8_t> buf(sz);
    const size_t written = llama_state_seq_get_data(e->ctx, buf.data(), buf.size(), 0);
    if (written == 0) return;
    buf.resize(written);

    size_t total = buf.size();
    for (const auto & s : e->kv_snaps) total += s.state.size();
    while (!e->kv_snaps.empty() && (e->kv_snaps.size() >= max_count || total > max_total)) {
        size_t oldest = 0;
        for (size_t i = 1; i < e->kv_snaps.size(); ++i) {
            if (e->kv_snaps[i].stamp < e->kv_snaps[oldest].stamp) oldest = i;
        }
        total -= e->kv_snaps[oldest].state.size();
        e->kv_snaps.erase(e->kv_snaps.begin() + static_cast<ptrdiff_t>(oldest));
    }
    e->kv_snaps.push_back({ toks, std::move(buf), ++e->kv_snap_clock });
}

std::mutex g_log_mu;
fastel_engine * g_log_engine = nullptr;

void engine_log(fastel_engine * e, int32_t level, const char * msg) {
    if (e && e->log_cb) e->log_cb(level, msg, e->log_user);
}

void llama_bridge_log(enum ggml_log_level level, const char * text, void * /*user*/) {
    fastel_engine * e = nullptr;
    {
        std::lock_guard<std::mutex> lock(g_log_mu);
        e = g_log_engine;
    }
    if (!e || !e->log_cb) return;
    int32_t lvl = FASTEL_LOG_INFO;
    switch (level) {
        case GGML_LOG_LEVEL_DEBUG: lvl = FASTEL_LOG_DEBUG; break;
        case GGML_LOG_LEVEL_WARN:  lvl = FASTEL_LOG_WARN;  break;
        case GGML_LOG_LEVEL_ERROR: lvl = FASTEL_LOG_ERROR; break;
        default: break;
    }
    e->log_cb(lvl, text, e->log_user);
}

void set_error(fastel_engine * e, const std::string & msg) {
    if (!e) return;
    e->last_error = msg;
    engine_log(e, FASTEL_LOG_ERROR, msg.c_str());
}

std::string gguf_err(std::string * err) {
    return err ? *err : std::string("unknown error");
}

} // namespace

#if defined(_MSC_VER)
#  pragma warning(push)
#  pragma warning(disable: 4996)
#elif defined(__GNUC__) || defined(__clang__)
#  pragma GCC diagnostic push
#  pragma GCC diagnostic ignored "-Wdeprecated-declarations"
#endif

extern "C" {

const char * fastel_version(void) {
    return "0.3.0";
}

fastel_engine * fastel_create(const fastel_config * cfg, fastel_log_cb log_cb, void * log_user) {
    static std::once_flag backend_once;
    std::call_once(backend_once, [] {
        fastel::edge0_select_discrete_gpu();
        llama_backend_init();
        llama_log_set(llama_bridge_log, nullptr);
    });

    auto * e = new fastel_engine();
    if (cfg) e->cfg = *cfg;
    if (e->cfg.n_threads <= 0) {
        // Edge0 scales with physical cores rather than SMT siblings.
        const int32_t cores = fastel::edge0_physical_cores() > 0
            ? fastel::edge0_physical_cores()
            : static_cast<int32_t>(std::thread::hardware_concurrency());
        e->cfg.n_threads = std::max(1, std::min<int32_t>(cores, 12));
    }
    if (e->cfg.n_batch <= 0) e->cfg.n_batch = 512;
    if (e->cfg.n_ubatch <= 0) e->cfg.n_ubatch = std::min<int32_t>(128, e->cfg.n_batch);
    if (e->cfg.use_mmap < 0) e->cfg.use_mmap = 1;
    if (e->cfg.kv_type < -1 || e->cfg.kv_type > FASTEL_KV_Q4_0) e->cfg.kv_type = FASTEL_KV_AUTO;
    if (e->cfg.moe_cache_cpu_share < 0.0f || e->cfg.moe_cache_cpu_share > 1.0f) {
        e->cfg.moe_cache_cpu_share = 0.0f;
    }
    if (e->cfg.seed < 0) e->cfg.seed = static_cast<int32_t>(time(nullptr) & 0x7fffffff);
    e->cfg.abi_version = FASTEL_ABI_VERSION;
    e->log_cb = log_cb;
    e->log_user = log_user;

    {
        std::lock_guard<std::mutex> lock(g_log_mu);
        g_log_engine = e;
    }
    return e;
}

void fastel_destroy(fastel_engine * e) {
    if (!e) return;
    free_draft(e);
    if (e->ctx) llama_free(e->ctx);
    if (e->model) llama_model_free(e->model);
    if (fastel::edge0_current_working_set_limit() > 0) {
        fastel::edge0_clear_working_set_budget(nullptr, 0);
    }
    {
        std::lock_guard<std::mutex> lock(g_log_mu);
        if (g_log_engine == e) g_log_engine = nullptr;
    }
    delete e;
}

int fastel_probe(const char * path, fastel_model_info * out) {
    if (!path || !out) return FASTEL_ERR_INVALID_ARG;
    fastel::GgufInfo g;
    std::string err;
    if (!fastel::probe_gguf(path, &g, &err)) return FASTEL_ERR_MODEL;

    memset(out, 0, sizeof(*out));
    snprintf(out->arch, sizeof(out->arch), "%s", g.arch.c_str());
    out->n_layer = g.n_layer;
    out->n_embd = g.n_embd;
    out->n_head = g.n_head;
    out->n_head_kv = g.n_head_kv;
    out->n_expert = g.n_expert;
    out->n_expert_used = g.n_expert_used;
    out->n_ctx_train = g.n_ctx_train;
    out->file_bytes = g.file_bytes;
    out->dense_bytes = g.dense_bytes;
    out->expert_bytes = g.expert_bytes;
    return FASTEL_OK;
}

int fastel_plan(const char * path, const fastel_config * in, fastel_model_info * out) {
    if (!path || !in || !out) return FASTEL_ERR_INVALID_ARG;

    fastel_model_info info{};
    const int rc = fastel_probe(path, &info);
    if (rc != FASTEL_OK) return rc;

    const size_t budget = memory_budget_bytes();
    const size_t compute = compute_reserve_bytes();

    fastel::GgufInfo g;
    std::string gerr;
    if (!fastel::probe_gguf(path, &g, &gerr)) return FASTEL_ERR_MODEL;

    const int32_t kv_t = resolve_kv_type(in->kv_type);
    const int32_t max_ctx = std::max<int32_t>(2048, info.n_ctx_train);
    int32_t chosen = 0;
    size_t chosen_kv = 0;
    bool unsupported = false;
    if (in->n_ctx > 0) {
        // Explicit request: honour it (clamped to the model's training context),
        // but still reject it if dense weights + KV + scratch exceed the budget.
        chosen = std::min<int32_t>(in->n_ctx, max_ctx);
        if (chosen < 512) chosen = 512;
        chosen_kv = kv_cache_bytes(g, chosen, kv_t);
        if (info.dense_bytes + chosen_kv + compute > budget) {
            unsupported = true;
        }
    } else {
        // Auto-fit is tuned for low-RAM interactive chat: 8K is enough for a
        // long conversation while keeping KV/recurrent state small and load fast.
        const int32_t candidates[] = { 2048, 4096, 8192 };
        for (int32_t ctx : candidates) {
            if (ctx > max_ctx) break;
            const size_t kv = kv_cache_bytes(g, ctx, kv_t);
            if (info.dense_bytes + kv + compute <= budget) {
                chosen = ctx;
                chosen_kv = kv;
            }
        }
        if (chosen == 0) unsupported = true;
    }

    if (chosen == 0) chosen = 2048;
    if (chosen_kv == 0) {
        chosen_kv = kv_cache_bytes(g, chosen, kv_t);
    }

    size_t hot = 0;
    const size_t fixed = info.dense_bytes + chosen_kv + compute;
    // Only mixture-of-experts checkpoints have a Tier-1 cache to fill; a dense
    // model is either fully resident or does not fit at all.
    const bool has_experts = info.expert_bytes > 0;
    if (has_experts && fixed < budget) hot = budget - fixed;

    const bool full = !has_experts || hot >= info.expert_bytes;

    info.n_ctx = chosen;
    info.hot_expert_bytes = in->hot_expert_bytes > 0 ? in->hot_expert_bytes : hot;
    info.full_residency = full ? 1 : 0;
    info.n_gpu_layers = in->n_gpu_layers;
    if (in->n_cpu_moe >= 0) {
        info.n_cpu_moe = in->n_cpu_moe;
    } else {
        info.n_cpu_moe = (info.expert_bytes > 0 && !full) ? info.n_layer : 0;
    }

    *out = info;
    return unsupported ? FASTEL_ERR_OOM : FASTEL_OK;
}

int fastel_load(fastel_engine * e, const char * path) {
    if (!e || !path) return FASTEL_ERR_INVALID_ARG;

    // Repeated loads must release the previous model/context first.
    free_draft(e);
    if (e->ctx) {
        llama_free(e->ctx);
        e->ctx = nullptr;
    }
    if (e->model) {
        llama_model_free(e->model);
        e->model = nullptr;
    }
    e->vocab = nullptr;
    e->prev_tokens.clear();
    e->chat_template.clear();

    fastel::GgufInfo g;
    std::string err;
    if (!fastel::probe_gguf(path, &g, &err)) {
        set_error(e, "probe failed: " + gguf_err(&err));
        return FASTEL_ERR_MODEL;
    }

    e->cfg.kv_type = resolve_kv_type(e->cfg.kv_type);

    fastel_model_info planned{};
    const int prc = fastel_plan(path, &e->cfg, &planned);
    if (prc == FASTEL_ERR_OOM) {
        set_error(e, "model does not fit this device");
        return FASTEL_ERR_OOM;
    }

    // Always release any working-set cap left over from a previous model load.
    e->ws_limit_bytes = 0;
    if (fastel::edge0_current_working_set_limit() > 0) {
        fastel::edge0_clear_working_set_budget(nullptr, 0);
    }

    llama_model_params mp = llama_model_default_params();
    // Auto (-1): offload to GPU when a GPU backend is available, CPU otherwise.
    const int32_t resolved_gpu_layers = resolve_gpu_layers(e->cfg.n_gpu_layers);
    mp.n_gpu_layers = resolved_gpu_layers;
    mp.load_mode = e->cfg.use_mmap ? LLAMA_LOAD_MODE_MMAP : LLAMA_LOAD_MODE_NONE;
    mp.lazy_mode = LLAMA_LAZY_MODE_AUTO;

    // Hard working-set caps page-fault decode weights and cost 2-3x speed. Apply
    // automatically only on genuinely RAM-starved CPU-only machines; explicit
    // positive memory_budget_mb still forces the requested cap.
    {
        size_t ws_bytes = 0;
        if (e->cfg.memory_budget_mb > 0) {
            ws_bytes = static_cast<size_t>(e->cfg.memory_budget_mb) * MB;
        } else if (e->cfg.memory_budget_mb == 0) {
            const size_t ram = total_ram_bytes();
            if (ram > 0 && ram < 10ull * 1024 * MB &&
                resolved_gpu_layers == 0 &&
                (g.dense_bytes + g.expert_bytes) > ram) {
                const size_t kv = kv_cache_bytes(g, planned.n_ctx, e->cfg.kv_type);
                ws_bytes = fastel::edge0_auto_working_set_bytes(ram, g.dense_bytes, g.expert_bytes, kv);
            }
        }
        if (ws_bytes > 0) {
            char ebuf[192] = {0};
            if (fastel::edge0_apply_working_set_budget(ws_bytes, ebuf, sizeof(ebuf))) {
                e->ws_limit_bytes = fastel::edge0_current_working_set_limit();
                char msg[192];
                std::snprintf(msg, sizeof(msg),
                              "memory budget: working set capped at %zu MB",
                              (e->ws_limit_bytes ? e->ws_limit_bytes : ws_bytes) / MB);
                engine_log(e, FASTEL_LOG_INFO, msg);
            } else if (ebuf[0]) {
                engine_log(e, FASTEL_LOG_WARN, ebuf);
            }
        }
    }

    e->patterns.clear();
    e->overrides.clear();

    int32_t n_cpu_moe = e->cfg.n_cpu_moe >= 0 ? e->cfg.n_cpu_moe : planned.n_cpu_moe;
    // An explicit positive MoE cache size with auto placement keeps experts on
    // the host so the VRAM cache has cold experts to cache.
    if (e->cfg.moe_cache_mb > 0 && e->cfg.n_cpu_moe < 0 &&
        g.expert_bytes > 0 && n_cpu_moe == 0 && resolved_gpu_layers > 0) {
        n_cpu_moe = std::max(1, g.n_layer);
    }
    e->info = planned;
    e->info.n_cpu_moe = n_cpu_moe;
    if (g.expert_bytes > 0 && n_cpu_moe > 0) {
        llama_model_tensor_buft_override * dummy = nullptr;
        (void) dummy;
        ggml_backend_dev_t cpu = ggml_backend_dev_by_type(GGML_BACKEND_DEVICE_TYPE_CPU);
        if (cpu) {
            ggml_backend_buffer_type_t cpu_buft = ggml_backend_dev_buffer_type(cpu);
            const int32_t layers = std::min<int32_t>(n_cpu_moe, std::max(1, g.n_layer));
            e->patterns.reserve(static_cast<size_t>(layers));
            for (int32_t i = 0; i < layers; ++i) {
                e->patterns.push_back("blk\\." + std::to_string(i) + "\\..*_exps.*");
            }
            e->overrides.reserve(e->patterns.size() + 1);
            for (const auto & p : e->patterns) {
                e->overrides.push_back({ p.c_str(), cpu_buft });
            }
            e->overrides.push_back({ nullptr, nullptr });
            mp.tensor_buft_overrides = e->overrides.data();
        }
    }

    e->model = llama_model_load_from_file(path, mp);
    if (!e->model) {
        e->model = nullptr;
        e->vocab = nullptr;
        set_error(e, "failed to load model");
        return FASTEL_ERR_MODEL;
    }

    const llama_vocab * vocab = llama_model_get_vocab(e->model);
    e->vocab = vocab;

    // chat template (optional)
    const int32_t need = llama_model_meta_val_str(e->model, "tokenizer.chat_template", nullptr, 0);
    if (need > 0) {
        e->chat_template.resize(static_cast<size_t>(need) + 1);
        const int32_t got = llama_model_meta_val_str(
            e->model, "tokenizer.chat_template", e->chat_template.data(), e->chat_template.size());
        if (got > 0) e->chat_template.resize(static_cast<size_t>(got));
        else e->chat_template.clear();
    }

    llama_context_params cp = llama_context_default_params();
    cp.n_ctx = static_cast<uint32_t>(planned.n_ctx > 0 ? planned.n_ctx : 4096);
    cp.n_batch = static_cast<uint32_t>(e->cfg.n_batch);
    cp.n_ubatch = static_cast<uint32_t>(std::min<int32_t>(e->cfg.n_ubatch, e->cfg.n_batch));
    cp.n_threads = e->cfg.n_threads;
    cp.n_threads_batch = e->cfg.n_threads;
    cp.type_k = kv_ggml_type(e->cfg.kv_type);
    cp.type_v = kv_ggml_type(e->cfg.kv_type);
    cp.flash_attn_type = e->cfg.flash_attn < 0
        ? LLAMA_FLASH_ATTN_TYPE_AUTO
        : (e->cfg.flash_attn ? LLAMA_FLASH_ATTN_TYPE_ENABLED : LLAMA_FLASH_ATTN_TYPE_DISABLED);
    cp.offload_kqv = true;
    cp.no_perf = false;

    // Device-side expert cache for host-resident MoE layers. 0 = auto: active
    // only when host experts and a GPU are both in play, sized from free VRAM
    // minus KV cache and compute/graph headroom.
    size_t moe_cache_size = 0;
    const float moe_cpu_share = e->cfg.moe_cache_cpu_share;
    const bool can_moe_cache = (g.expert_bytes > 0 && n_cpu_moe > 0 && resolved_gpu_layers > 0);
    if (can_moe_cache && e->cfg.moe_cache_mb >= 0) {
        const int32_t host_layers = std::max<int32_t>(1, std::min<int32_t>(n_cpu_moe, std::max(1, g.n_layer)));
        const size_t per_expert = (g.n_expert > 0)
            ? (g.expert_bytes / static_cast<size_t>(host_layers)) / static_cast<size_t>(g.n_expert)
            : 0;
        const size_t min_bytes = static_cast<size_t>(
            static_cast<double>(per_expert) * host_layers *
            static_cast<double>(std::max(1, g.n_expert_used) + 4) * 1.25);
        const size_t free_vram = free_gpu_vram_bytes();
        const size_t reserve = kv_cache_bytes(g, planned.n_ctx, e->cfg.kv_type) + 1024ull * MB;
        const size_t avail = free_vram > reserve ? free_vram - reserve : 0;
        if (e->cfg.moe_cache_mb > 0) {
            moe_cache_size = static_cast<size_t>(e->cfg.moe_cache_mb) * MB;
        } else if (avail > min_bytes) {
            moe_cache_size = std::min<size_t>(avail, 6ull * 1024 * MB);
        }
        if (moe_cache_size > 0 && moe_cache_size < min_bytes) moe_cache_size = 0;
    }
    cp.moe_cache_size = moe_cache_size;
    cp.moe_cache_cpu_share = moe_cpu_share;

    e->ctx = llama_init_from_model(e->model, cp);
    if (!e->ctx && moe_cache_size > 0) {
        char msg[160];
        std::snprintf(msg, sizeof(msg),
                      "MoE cache of %zu MB did not fit; retrying without it",
                      moe_cache_size / MB);
        engine_log(e, FASTEL_LOG_WARN, msg);
        cp.moe_cache_size = 0;
        moe_cache_size = 0;
        e->ctx = llama_init_from_model(e->model, cp);
    }
    e->moe_cache_bytes = e->ctx ? moe_cache_size : 0;
    if (moe_cache_size > 0 && e->ctx) {
        char msg[160];
        std::snprintf(msg, sizeof(msg), "MoE VRAM cache active: %zu MB (cpu_share=%.2f)",
                      moe_cache_size / MB, static_cast<double>(moe_cpu_share));
        engine_log(e, FASTEL_LOG_INFO, msg);
    }
    if (!e->ctx) {
        e->ctx = nullptr;
        llama_model_free(e->model);
        e->model = nullptr;
        e->vocab = nullptr;
        e->chat_template.clear();
        set_error(e, "failed to create context (out of memory?)");
        return FASTEL_ERR_CONTEXT;
    }

    e->info.n_gpu_layers = resolved_gpu_layers;
    e->hot_bytes = planned.hot_expert_bytes;
    e->cancel.store(false);
    e->last_error.clear();
    e->prev_tokens.clear();
    e->rss_peak = current_rss_bytes();
    return FASTEL_OK;
}

int fastel_chat(fastel_engine * e,
                const fastel_message * msgs,
                int32_t n_msgs,
                const fastel_sampling * sampling,
                fastel_token_cb on_token,
                void * user) {
    if (!e || !e->ctx || !e->model || !msgs || n_msgs <= 0) return FASTEL_ERR_INVALID_ARG;

    e->cancel.store(false);
    e->last_error.clear();

    const auto t_start = std::chrono::steady_clock::now();

    std::vector<std::string> role_storage;
    std::vector<std::string> content_storage;
    role_storage.reserve(static_cast<size_t>(n_msgs) + 1);
    content_storage.reserve(static_cast<size_t>(n_msgs) + 1);
    for (int32_t i = 0; i < n_msgs; ++i) {
        role_storage.emplace_back(msgs[i].role ? msgs[i].role : "user");
        content_storage.emplace_back(msgs[i].content ? msgs[i].content : "");
    }

    // Edge0-8B (Bailing V3) enables <think> mode by default in its template.
    // Direct thinking off by default for low latency, unless the caller asks
    // for the model default (-1) or on (1).
    if (e->cfg.thinking >= 0 &&
        e->chat_template.find("detailed thinking") != std::string::npos) {
        bool has_directive = false;
        int32_t sys_idx = -1;
        for (int32_t i = 0; i < static_cast<int32_t>(role_storage.size()); ++i) {
            if (role_storage[static_cast<size_t>(i)] == "system") {
                sys_idx = i;
                if (content_storage[static_cast<size_t>(i)].find("detailed thinking") !=
                    std::string::npos) {
                    has_directive = true;
                }
                break;
            }
        }
        if (!has_directive) {
            const char * directive = e->cfg.thinking ? "detailed thinking on"
                                                     : "detailed thinking off";
            if (sys_idx >= 0) {
                auto & content = content_storage[static_cast<size_t>(sys_idx)];
                if (!content.empty()) content += "\n";
                content += directive;
            } else {
                role_storage.insert(role_storage.begin(), "system");
                content_storage.insert(content_storage.begin(), directive);
            }
        }
    }

    std::vector<llama_chat_message> chat;
    chat.reserve(role_storage.size());
    for (size_t i = 0; i < role_storage.size(); ++i) {
        chat.push_back({ role_storage[i].c_str(), content_storage[i].c_str() });
    }

    const char * tmpl = e->chat_template.empty() ? nullptr : e->chat_template.c_str();

    int32_t need = llama_chat_apply_template(tmpl, chat.data(), chat.size(), true, nullptr, 0);
    std::string prompt;
    if (need > 0) {
        prompt.resize(static_cast<size_t>(need));
        const int32_t got = llama_chat_apply_template(
            tmpl, chat.data(), chat.size(), true, prompt.data(), need);
        if (got < 0) {
            need = -1;
        } else {
            prompt.resize(static_cast<size_t>(got));
        }
    }
    if (need <= 0) {
        prompt.clear();
        for (const auto & m : chat) {
            prompt += "<|im_start|>";
            prompt += m.role;
            prompt += "\n";
            prompt += m.content;
            prompt += "<|im_end|>\n";
        }
        prompt += "<|im_start|>assistant\n";
    }

    const llama_vocab * vocab = e->vocab;
    const int32_t n_prompt = -llama_tokenize(vocab, prompt.c_str(), static_cast<int32_t>(prompt.size()),
                                             nullptr, 0, true, true);
    if (n_prompt <= 0) {
        set_error(e, "tokenization failed");
        return FASTEL_ERR_INTERNAL;
    }

    std::vector<llama_token> tokens(static_cast<size_t>(n_prompt));
    if (llama_tokenize(vocab, prompt.c_str(), static_cast<int32_t>(prompt.size()),
                       tokens.data(), n_prompt, true, true) < 0) {
        set_error(e, "tokenization failed");
        return FASTEL_ERR_INTERNAL;
    }

    const uint32_t n_ctx = llama_n_ctx(e->ctx);
    if (static_cast<uint32_t>(n_prompt) + 8 >= n_ctx) {
        set_error(e, "prompt does not fit the context window");
        return FASTEL_ERR_CONTEXT;
    }

    const int32_t n_batch = e->cfg.n_batch > 0 ? e->cfg.n_batch : 512;
    const bool draft_loaded = (e->draft_ctx != nullptr && e->draft_max_tokens > 0 && e->draft_vocab != nullptr);
    const bool spec_allowed = !draft_loaded && e->cfg.spec_ngram > 0 &&
        !llama_model_is_recurrent(e->model) && !llama_model_is_hybrid(e->model);
    const int32_t spec_m_max = spec_allowed ? std::min<int32_t>(e->cfg.spec_ngram, 128) : 0;
    const int32_t draft_m_max = draft_loaded ? std::min<int32_t>(e->draft_max_tokens, 16) : 0;
    const int32_t b_cap = std::max<int32_t>(n_batch, std::max(spec_m_max, draft_m_max) + 2);

    // Preallocated token arrays avoid the per-token unordered_set allocations of
    // llama_batch_ext on every decode step.
    std::vector<llama_token> b_tok(static_cast<size_t>(b_cap));
    std::vector<llama_pos> b_pos(static_cast<size_t>(b_cap));
    std::vector<int32_t> b_nseq(static_cast<size_t>(b_cap), 1);
    std::vector<llama_seq_id> b_seq_ids(static_cast<size_t>(b_cap), 0);
    std::vector<llama_seq_id *> b_seq_ptr(static_cast<size_t>(b_cap));
    std::vector<int8_t> b_logits(static_cast<size_t>(b_cap), 1);
    for (int32_t i = 0; i < b_cap; ++i) b_seq_ptr[static_cast<size_t>(i)] = &b_seq_ids[static_cast<size_t>(i)];

    llama_batch lbatch{};
    lbatch.token = b_tok.data();
    lbatch.embd = nullptr;
    lbatch.pos = b_pos.data();
    lbatch.n_seq_id = b_nseq.data();
    lbatch.seq_id = b_seq_ptr.data();
    lbatch.logits = b_logits.data();

    const uint32_t draft_n_ctx = draft_loaded ? llama_n_ctx(e->draft_ctx) : 0;
    const int32_t d_batch_cap = std::max<int32_t>(n_batch, draft_m_max + 4);
    std::vector<llama_token> d_tok(static_cast<size_t>(d_batch_cap));
    std::vector<llama_pos> d_pos(static_cast<size_t>(d_batch_cap));
    std::vector<int32_t> d_nseq(static_cast<size_t>(d_batch_cap), 1);
    std::vector<llama_seq_id> d_seq_ids(static_cast<size_t>(d_batch_cap), 0);
    std::vector<llama_seq_id *> d_seq_ptr(static_cast<size_t>(d_batch_cap));
    std::vector<int8_t> d_log(static_cast<size_t>(d_batch_cap), 0);
    for (int32_t i = 0; i < d_batch_cap; ++i) d_seq_ptr[static_cast<size_t>(i)] = &d_seq_ids[static_cast<size_t>(i)];
    llama_batch dbatch{};
    dbatch.token = d_tok.data();
    dbatch.embd = nullptr;
    dbatch.pos = d_pos.data();
    dbatch.n_seq_id = d_nseq.data();
    dbatch.seq_id = d_seq_ptr.data();
    dbatch.logits = d_log.data();

    // Multi-turn prefix reuse + KV snapshot bank: first cache whatever is in KV
    // right now (previous conversation), then look for a longer matching prefix
    // either in the live KV or in any stored snapshot.
    llama_memory_t mem = llama_get_memory(e->ctx);
    kv_snap_store(e, e->prev_tokens);

    size_t common_prefix = 0;
    if (e->cfg.reuse_cache && !e->prev_tokens.empty()) {
        const size_t limit = std::min(e->prev_tokens.size(), tokens.size());
        while (common_prefix < limit &&
               e->prev_tokens[common_prefix] == tokens[common_prefix]) {
            ++common_prefix;
        }
        if (common_prefix == tokens.size() && !tokens.empty()) {
            common_prefix = tokens.size() - 1;
        }
    }

    bool snap_loaded = false;
    const bool snap_enabled = std::getenv("FASTEL_DISABLE_KV_SNAP") == nullptr;
    if (e->cfg.reuse_cache && snap_enabled && !tokens.empty()) {
        int best_idx = -1;
        size_t best_match = common_prefix;
        for (size_t i = 0; i < e->kv_snaps.size(); ++i) {
            const auto & s = e->kv_snaps[i];
            size_t m = 0;
            const size_t lim = std::min(s.tokens.size(), tokens.size() - 1);
            while (m < lim && s.tokens[m] == tokens[m]) ++m;
            if (m > best_match) {
                best_match = m;
                best_idx = static_cast<int>(i);
            }
        }
        if (best_idx >= 0 && best_match >= 32) {
            auto & s = e->kv_snaps[static_cast<size_t>(best_idx)];
            llama_memory_clear(mem, true);
            const size_t rd = llama_state_seq_set_data(e->ctx, s.state.data(), s.state.size(), 0);
            if (rd > 0) {
                common_prefix = best_match;
                snap_loaded = true;
                s.stamp = ++e->kv_snap_clock;
                char sbuf[128];
                std::snprintf(sbuf, sizeof(sbuf), "KV snapshot restored: %zu prefix tokens kept", common_prefix);
                engine_log(e, FASTEL_LOG_INFO, sbuf);
            }
        }
    }

    bool reuse = common_prefix > 0;
    if (reuse) {
        if (!llama_memory_seq_rm(mem, 0, static_cast<llama_pos>(common_prefix), -1)) {
            reuse = false;
        }
    }
    if (!reuse) {
        llama_memory_clear(mem, true);
        common_prefix = 0;
    }
    (void) snap_loaded;

    // prefill
    int32_t n_past = static_cast<int32_t>(common_prefix);
    auto run_prefill = [&](int32_t start) -> int {
        n_past = start;
        while (n_past < n_prompt) {
            if (e->cancel.load()) return FASTEL_ERR_CANCELLED;
            const int32_t n = std::min(n_batch, n_prompt - n_past);
            for (int32_t i = 0; i < n; ++i) {
                b_tok[static_cast<size_t>(i)] = tokens[static_cast<size_t>(n_past + i)];
                b_pos[static_cast<size_t>(i)] = n_past + i;
                b_logits[static_cast<size_t>(i)] = (i == n - 1) ? 1 : 0;
            }
            lbatch.n_tokens = n;
            if (llama_decode(e->ctx, lbatch) != 0) {
                return FASTEL_ERR_CONTEXT;
            }
            n_past += n;
        }
        return FASTEL_OK;
    };

    int prefill_rc = run_prefill(static_cast<int32_t>(common_prefix));
    if (prefill_rc != FASTEL_OK && common_prefix > 0 &&
        prefill_rc != FASTEL_ERR_CANCELLED) {
        llama_memory_clear(mem, true);
        common_prefix = 0;
        prefill_rc = run_prefill(0);
    }
    if (prefill_rc != FASTEL_OK) {
        llama_memory_clear(mem, true);
        e->prev_tokens.clear();
        set_error(e, prefill_rc == FASTEL_ERR_CANCELLED
                         ? "cancelled"
                         : "prompt evaluation failed");
        return prefill_rc;
    }
    // Sync the draft model's KV cache to the prompt prefix in the target KV.
    llama_memory_t dmem = draft_loaded ? llama_get_memory(e->draft_ctx) : nullptr;
    bool use_draft = draft_loaded && static_cast<uint32_t>(n_prompt) + 32 < draft_n_ctx;
    int32_t draft_past = 0;
    if (draft_loaded) {
        size_t d_common = 0;
        if (use_draft && e->cfg.reuse_cache && !e->draft_prev_tokens.empty()) {
            const size_t lim = std::min(e->draft_prev_tokens.size(), static_cast<size_t>(n_prompt));
            while (d_common < lim && e->draft_prev_tokens[d_common] == tokens[d_common]) ++d_common;
        }
        bool d_reuse = use_draft && d_common > 0 &&
            llama_memory_seq_rm(dmem, 0, static_cast<llama_pos>(d_common), -1);
        if (!d_reuse) {
            llama_memory_clear(dmem, true);
            d_common = 0;
        }
        int32_t dp = static_cast<int32_t>(d_common);
        while (use_draft && dp < n_prompt) {
            if (e->cancel.load()) { use_draft = false; break; }
            const int32_t n = std::min(n_batch, n_prompt - dp);
            for (int32_t i = 0; i < n; ++i) {
                d_tok[static_cast<size_t>(i)] = tokens[static_cast<size_t>(dp + i)];
                d_pos[static_cast<size_t>(i)] = dp + i;
                d_log[static_cast<size_t>(i)] = 0;
            }
            dbatch.n_tokens = n;
            if (llama_decode(e->draft_ctx, dbatch) != 0) {
                use_draft = false;
                break;
            }
            dp += n;
        }
        if (!use_draft || dp != n_prompt) {
            llama_memory_clear(dmem, true);
            e->draft_prev_tokens.clear();
            use_draft = false;
        }
        draft_past = use_draft ? n_prompt : 0;
    }

    const auto t_prefill = std::chrono::steady_clock::now();
    std::vector<llama_token> kv_tokens(tokens.begin(), tokens.end());

    // sampler chain
    auto sparams = llama_sampler_chain_default_params();
    sparams.no_perf = false;
    llama_sampler * smpl = llama_sampler_chain_init(sparams);

    const fastel_sampling def{};
    const fastel_sampling & sp = sampling ? *sampling : def;
    const int32_t top_k = sp.top_k > 0 ? sp.top_k : 40;
    const float top_p = sp.top_p > 0.0f ? sp.top_p : 0.95f;
    const float min_p = sp.min_p > 0.0f ? sp.min_p : 0.05f;
    const float temp = (sampling == nullptr)
        ? 0.8f
        : (sp.temperature >= 0.0f ? sp.temperature : 0.8f);
    const float repeat = sp.repeat_penalty > 0.0f ? sp.repeat_penalty : 1.1f;

    llama_sampler_chain_add(smpl, llama_sampler_init_penalties(
        llama_vocab_n_tokens(vocab), 64, repeat, 0.0f, 0.0f));
    if (temp <= 0.0f) {
        llama_sampler_chain_add(smpl, llama_sampler_init_greedy());
    } else {
        llama_sampler_chain_add(smpl, llama_sampler_init_top_k(top_k));
        llama_sampler_chain_add(smpl, llama_sampler_init_top_p(top_p, 1));
        llama_sampler_chain_add(smpl, llama_sampler_init_min_p(min_p, 1));
        llama_sampler_chain_add(smpl, llama_sampler_init_temp(temp));
        const int32_t seed_value = (sampling == nullptr)
            ? e->cfg.seed
            : (sp.seed >= 0 ? sp.seed : e->cfg.seed);
        llama_sampler_chain_add(smpl, llama_sampler_init_dist(
            static_cast<uint32_t>(seed_value)));
    }

    const int32_t max_tokens = sp.max_tokens > 0 ? sp.max_tokens : (static_cast<int32_t>(n_ctx) - n_prompt);
    std::string pending;
    int32_t n_gen = 0;
    int rc = FASTEL_OK;
    bool have_first = false;
    bool user_stopped = false;
    std::chrono::steady_clock::time_point t_first{};

    auto emit_token = [&](llama_token tok, bool * stop_cb) {
        char buf[1024];
        int32_t n = llama_token_to_piece(vocab, tok, buf, sizeof(buf), 0, true);
        if (n < 0) {
            std::vector<char> big(static_cast<size_t>(-n) + 1);
            n = llama_token_to_piece(vocab, tok, big.data(), static_cast<int32_t>(big.size()), 0, true);
            if (n > 0) pending.append(big.data(), static_cast<size_t>(n));
        } else if (n > 0) {
            pending.append(buf, static_cast<size_t>(n));
        }
        size_t valid = 0;
        const bool complete = is_valid_utf8_prefix(pending, &valid);
        if (complete || valid > 0) {
            if (!have_first) {
                have_first = true;
                t_first = std::chrono::steady_clock::now();
            }
            if (on_token && valid > 0) {
                if (on_token(pending.data(), static_cast<int32_t>(valid), user) != 0) {
                    pending.erase(0, valid);
                    *stop_cb = true;
                }
            }
            pending.erase(0, valid);
        }
    };

    std::vector<llama_token> drafts;
    int32_t spec_checked = 0;
    int32_t spec_accepted = 0;
    const int32_t active_spec_max = use_draft ? draft_m_max : spec_m_max;
    int32_t m_adapt = std::min<int32_t>(active_spec_max, 4);
    int32_t spec_cooldown = 0;
    int32_t spec_zero_streak = 0;

    auto sync_draft_kv = [&](int32_t target_len) {
        if (!use_draft) return;
        if (draft_past > target_len) {
            if (!llama_memory_seq_rm(dmem, 0, static_cast<llama_pos>(target_len), -1)) {
                llama_memory_clear(dmem, true);
                use_draft = false;
                draft_past = 0;
                return;
            }
            draft_past = target_len;
        }
        while (use_draft && draft_past < target_len) {
            d_tok[0] = kv_tokens[static_cast<size_t>(draft_past)];
            d_pos[0] = draft_past;
            d_log[0] = 1;
            dbatch.n_tokens = 1;
            if (llama_decode(e->draft_ctx, dbatch) != 0) {
                llama_memory_clear(dmem, true);
                use_draft = false;
                draft_past = 0;
                return;
            }
            ++draft_past;
        }
    };

    auto draft_argmax_step = [&](llama_token tok, llama_pos pos) -> llama_token {
        d_tok[0] = tok;
        d_pos[0] = pos;
        d_log[0] = 1;
        dbatch.n_tokens = 1;
        if (llama_decode(e->draft_ctx, dbatch) != 0) return LLAMA_TOKEN_NULL;
        const float * lg = llama_get_logits_ith(e->draft_ctx, -1);
        if (!lg) return LLAMA_TOKEN_NULL;
        const int32_t nv = llama_vocab_n_tokens(e->draft_vocab);
        int32_t best = 0;
        float bestv = lg[0];
        for (int32_t v = 1; v < nv; ++v) {
            if (lg[v] > bestv) { bestv = lg[v]; best = v; }
        }
        return static_cast<llama_token>(best);
    };

    llama_token last_tok = llama_sampler_sample(smpl, e->ctx, -1);
    for (;;) {
        if (e->cancel.load()) { rc = FASTEL_ERR_CANCELLED; break; }
        if (n_gen >= max_tokens || user_stopped) break;
        if (llama_vocab_is_eog(vocab, last_tok)) break;
        if (static_cast<uint32_t>(n_past) + 1 >= n_ctx) break;

        bool stop_cb = false;
        emit_token(last_tok, &stop_cb);
        ++n_gen;
        if (stop_cb) { user_stopped = true; break; }

        drafts.clear();
        if (use_draft) {
            const int32_t d_room = static_cast<int32_t>(draft_n_ctx) - draft_past - 4;
            const int32_t t_room = static_cast<int32_t>(n_ctx) - n_past - 2;
            int32_t m_cap = std::min<int32_t>(m_adapt, std::min(d_room, t_room));
            m_cap = std::min<int32_t>(m_cap, std::max<int32_t>(0, max_tokens - n_gen));
            if (m_cap > 0) {
                llama_token cur = last_tok;
                for (int32_t k = 0; k < m_cap; ++k) {
                    if (e->cancel.load()) break;
                    const llama_token d = draft_argmax_step(cur, draft_past);
                    ++draft_past;
                    if (d == LLAMA_TOKEN_NULL || llama_vocab_is_eog(e->draft_vocab, d)) break;
                    drafts.push_back(d);
                    cur = d;
                }
            }
        } else if (spec_m_max > 0) {
            if (spec_cooldown > 0) {
                --spec_cooldown;
            } else {
                size_t room = static_cast<size_t>(n_ctx) - static_cast<size_t>(n_past) - 2;
                int32_t m_cap = std::min<int32_t>(m_adapt, static_cast<int32_t>(room));
                m_cap = std::min<int32_t>(m_cap, std::max<int32_t>(0, max_tokens - n_gen));
                if (m_cap > 0) ngram_draft_tokens(kv_tokens, last_tok, m_cap, drafts);
            }
        }
        const int32_t m_draft = static_cast<int32_t>(drafts.size());
        const int32_t n_verify = 1 + m_draft;
        const int32_t batch_end_pos = n_past + n_verify;

        b_tok[0] = last_tok;
        b_pos[0] = n_past;
        b_logits[0] = 1;
        for (int32_t i = 0; i < m_draft; ++i) {
            b_tok[static_cast<size_t>(i + 1)] = drafts[static_cast<size_t>(i)];
            b_pos[static_cast<size_t>(i + 1)] = n_past + i + 1;
            b_logits[static_cast<size_t>(i + 1)] = 1;
        }
        lbatch.n_tokens = n_verify;
        if (llama_decode(e->ctx, lbatch) != 0) {
            rc = FASTEL_ERR_CONTEXT;
            break;
        }
        kv_tokens.push_back(last_tok);
        ++n_past;

        if (m_draft == 0) {
            if (use_draft) sync_draft_kv(n_past);
            last_tok = llama_sampler_sample(smpl, e->ctx, -1);
            continue;
        }

        llama_token next_tok = LLAMA_TOKEN_NULL;
        int32_t accepted_round = 0;
        for (int32_t i = 0; i < m_draft; ++i) {
            const llama_token cand = llama_sampler_sample(smpl, e->ctx, i);
            ++spec_checked;
            if (cand == drafts[static_cast<size_t>(i)] &&
                !llama_vocab_is_eog(vocab, drafts[static_cast<size_t>(i)])) {
                ++spec_accepted;
                ++accepted_round;
                kv_tokens.push_back(drafts[static_cast<size_t>(i)]);
                ++n_past;
                bool dstop = false;
                emit_token(drafts[static_cast<size_t>(i)], &dstop);
                ++n_gen;
                if (dstop || n_gen >= max_tokens ||
                    static_cast<uint32_t>(n_past) + 1 >= n_ctx) {
                    if (n_past < batch_end_pos) {
                        llama_memory_seq_rm(mem, 0, n_past, -1);
                    }
                    user_stopped = true;
                    break;
                }
            } else {
                next_tok = cand;
                break;
            }
        }
        if (active_spec_max > 0 && m_draft > 0) {
            if (accepted_round == m_draft) {
                spec_zero_streak = 0;
                m_adapt = std::min<int32_t>(active_spec_max, m_adapt + 2);
            } else if (accepted_round == 0) {
                ++spec_zero_streak;
                if (spec_zero_streak >= 3) {
                    spec_cooldown = 24;
                    spec_zero_streak = 0;
                    m_adapt = std::min<int32_t>(active_spec_max, 4);
                } else {
                    m_adapt = std::max<int32_t>(2, m_adapt / 2);
                }
            } else {
                spec_zero_streak = 0;
                m_adapt = std::max<int32_t>(2, std::min<int32_t>(m_adapt, accepted_round + 2));
            }
        }
        if (user_stopped) {
            if (use_draft) sync_draft_kv(n_past);
            break;
        }
        if (next_tok == LLAMA_TOKEN_NULL) {
            next_tok = llama_sampler_sample(smpl, e->ctx, m_draft);
        }
        if (n_past < batch_end_pos) {
            llama_memory_seq_rm(mem, 0, n_past, -1);
        }
        if (use_draft) sync_draft_kv(n_past);
        last_tok = next_tok;
    }

    if (rc == FASTEL_OK && !pending.empty() && on_token) {
        on_token(pending.data(), static_cast<int32_t>(pending.size()), user);
    }
    if (user_stopped) rc = FASTEL_OK;

    const auto t_end = std::chrono::steady_clock::now();
    auto secs = [](std::chrono::steady_clock::time_point a,
                   std::chrono::steady_clock::time_point b) {
        return std::chrono::duration<double>(b - a).count();
    };
    e->last_prefill_seconds = secs(t_start, t_prefill);
    e->last_prompt_tokens = n_prompt;
    e->last_computed_tokens = n_prompt - static_cast<int32_t>(common_prefix);
    e->last_generated_tokens = n_gen;
    e->last_first_token_seconds = have_first ? secs(t_start, t_first) : 0.0;
    e->last_decode_seconds = have_first ? secs(t_first, t_end) : 0.0;
    e->last_decode_tps_exact = (have_first && n_gen > 1 && e->last_decode_seconds > 0.0)
        ? static_cast<double>(n_gen - 1) / e->last_decode_seconds : 0.0;
    e->last_spec_checked = spec_checked;
    e->last_spec_accepted = spec_accepted;

    if (spec_m_max > 0 && spec_checked > 0) {
        char sbuf[192];
        std::snprintf(sbuf, sizeof(sbuf),
                      "ngram spec: %d/%d accepted (%.1f%%), max draft %d",
                      spec_accepted, spec_checked,
                      100.0 * static_cast<double>(spec_accepted) / spec_checked,
                      spec_m_max);
        engine_log(e, FASTEL_LOG_INFO, sbuf);
    } else if (use_draft && spec_checked > 0) {
        char sbuf[192];
        std::snprintf(sbuf, sizeof(sbuf),
                      "draft model spec: %d/%d accepted (%.1f%%), max draft %d",
                      spec_accepted, spec_checked,
                      100.0 * static_cast<double>(spec_accepted) / spec_checked,
                      draft_m_max);
        engine_log(e, FASTEL_LOG_INFO, sbuf);
    }

    if (rc == FASTEL_OK || rc == FASTEL_ERR_CANCELLED) {
        e->prev_tokens.swap(kv_tokens);
        kv_snap_store(e, e->prev_tokens);
    } else {
        e->prev_tokens.clear();
        llama_memory_clear(mem, true);
    }
    if (draft_loaded) {
        if (!e->prev_tokens.empty() || rc == FASTEL_OK) {
            if (llama_memory_seq_rm(dmem, 0, static_cast<llama_pos>(e->prev_tokens.size()), -1)) {
                e->draft_prev_tokens = e->prev_tokens;
            } else {
                llama_memory_clear(dmem, true);
                e->draft_prev_tokens.clear();
            }
        } else {
            llama_memory_clear(dmem, true);
            e->draft_prev_tokens.clear();
        }
    }

    llama_sampler_free(smpl);

    e->rss_peak = std::max(e->rss_peak, current_rss_bytes());
    if (rc == FASTEL_ERR_CONTEXT) set_error(e, "generation failed");
    return rc;
}

int fastel_reset(fastel_engine * e) {
    if (!e || !e->ctx) return FASTEL_ERR_INVALID_ARG;
    kv_snap_store(e, e->prev_tokens);
    llama_memory_clear(llama_get_memory(e->ctx), true);
    e->prev_tokens.clear();
    if (e->draft_ctx) llama_memory_clear(llama_get_memory(e->draft_ctx), true);
    e->draft_prev_tokens.clear();
    return FASTEL_OK;
}

int fastel_set_draft_model(fastel_engine * e, const char * path, int32_t max_draft_tokens) {
    if (!e || !e->ctx || !e->vocab) return FASTEL_ERR_INVALID_ARG;
    if (!path || path[0] == '\0' || max_draft_tokens <= 0) {
        free_draft(e);
        return FASTEL_OK;
    }

    free_draft(e);

    llama_model_params mp = llama_model_default_params();
    mp.n_gpu_layers = (e->cfg.n_gpu_layers == 0) ? 0 : (has_gpu_device() ? 99 : 0);
    mp.load_mode = e->cfg.use_mmap ? LLAMA_LOAD_MODE_MMAP : LLAMA_LOAD_MODE_NONE;

    e->draft_model = llama_model_load_from_file(path, mp);
    if (!e->draft_model) {
        set_error(e, "draft model failed to load");
        return FASTEL_ERR_MODEL;
    }
    e->draft_vocab = llama_model_get_vocab(e->draft_model);

    // Vocabulary compatibility check: same size and identical token strings.
    const int32_t nv_target = llama_vocab_n_tokens(e->vocab);
    const int32_t nv_draft = llama_vocab_n_tokens(e->draft_vocab);
    bool vocab_ok = (nv_target > 0 && nv_target == nv_draft);
    if (vocab_ok) {
        const int32_t probes[] = { 0, 1, 2, 10, 50, 128, 500, 1500, 10000, 50000, 100000, 140000 };
        for (int32_t probe : probes) {
            if (probe >= nv_target) continue;
            char a[256], b[256];
            const int32_t na = llama_token_to_piece(e->vocab, probe, a, sizeof(a), 0, true);
            const int32_t nb = llama_token_to_piece(e->draft_vocab, probe, b, sizeof(b), 0, true);
            if (na != nb || na < 0 || (na > 0 && std::memcmp(a, b, static_cast<size_t>(na)) != 0)) {
                vocab_ok = false;
                break;
            }
        }
        char la[64], lb[64];
        const int32_t la_n = llama_token_to_piece(e->vocab, nv_target - 1, la, sizeof(la), 0, true);
        const int32_t lb_n = llama_token_to_piece(e->draft_vocab, nv_draft - 1, lb, sizeof(lb), 0, true);
        if (la_n != lb_n || la_n < 0 || (la_n > 0 && std::memcmp(la, lb, static_cast<size_t>(la_n)) != 0)) {
            vocab_ok = false;
        }
    }
    if (!vocab_ok) {
        free_draft(e);
        set_error(e, "draft model vocabulary does not match target model");
        return FASTEL_ERR_UNSUPPORTED;
    }

    llama_context_params cp = llama_context_default_params();
    const uint32_t target_ctx = llama_n_ctx(e->ctx);
    cp.n_ctx = std::min<uint32_t>(std::max<uint32_t>(target_ctx, 4096), 32768u);
    cp.n_batch = 512;
    cp.n_ubatch = 128;
    cp.n_threads = e->cfg.n_threads;
    cp.n_threads_batch = e->cfg.n_threads;
    cp.type_k = kv_ggml_type(e->cfg.kv_type);
    cp.type_v = kv_ggml_type(e->cfg.kv_type);
    cp.flash_attn_type = e->cfg.flash_attn < 0
        ? LLAMA_FLASH_ATTN_TYPE_AUTO
        : (e->cfg.flash_attn ? LLAMA_FLASH_ATTN_TYPE_ENABLED : LLAMA_FLASH_ATTN_TYPE_DISABLED);
    cp.offload_kqv = true;
    cp.no_perf = true;

    e->draft_ctx = llama_init_from_model(e->draft_model, cp);
    if (!e->draft_ctx) {
        free_draft(e);
        set_error(e, "failed to create draft context");
        return FASTEL_ERR_CONTEXT;
    }
    e->draft_max_tokens = std::max(1, std::min<int32_t>(max_draft_tokens, 16));
    e->draft_prev_tokens.clear();

    char msg[160];
    std::snprintf(msg, sizeof(msg), "lossless draft model active: max draft %d tokens (ctx %u)",
                  e->draft_max_tokens, cp.n_ctx);
    engine_log(e, FASTEL_LOG_INFO, msg);
    return FASTEL_OK;
}

void fastel_cancel(fastel_engine * e) {
    if (e) e->cancel.store(true);
}

int fastel_benchmark(fastel_engine * e, int32_t n_predict, fastel_bench * out) {
    if (!e || !out) return FASTEL_ERR_INVALID_ARG;
    if (n_predict <= 0) n_predict = 64;

    // Cold, clean run: clear any KV cache / conversation prefix left by prior
    // chats and reset timing and telemetry before measuring.
    const int reset_rc = fastel_reset(e);
    if (reset_rc != FASTEL_OK) return reset_rc;
    e->last_prefill_seconds = 0.0;
    e->last_first_token_seconds = 0.0;
    e->last_decode_seconds = 0.0;
    e->last_prompt_tokens = 0;
    e->last_computed_tokens = 0;
    e->last_generated_tokens = 0;
    e->hot_bytes = 0;
    e->hot_experts = 0;
    e->hot_hits = 0;
    e->hot_misses = 0;
    e->flash_read_bytes = 0;
    e->rss_peak = current_rss_bytes();

    const fastel_message msg{ "user", "Write a short paragraph about Baku in Azerbaijani." };
    fastel_sampling sp{};
    sp.temperature = 0.2f;
    sp.top_k = 20;
    sp.top_p = 0.9f;
    sp.min_p = 0.05f;
    sp.repeat_penalty = 1.05f;
    sp.max_tokens = n_predict;
    sp.seed = 42;

    struct bench_state {
        double first_ms = 0.0;
        double last_ms = 0.0;
        int32_t count = 0;
        std::chrono::steady_clock::time_point t0;
    } state{ 0.0, 0.0, 0, std::chrono::steady_clock::now() };

    auto cb = [](const char *, int32_t, void * user) -> int {
        auto * s = static_cast<bench_state *>(user);
        const auto now = std::chrono::steady_clock::now();
        const double ms = std::chrono::duration<double, std::milli>(now - s->t0).count();
        if (s->count == 0) s->first_ms = ms;
        s->last_ms = ms;
        ++s->count;
        return 0;
    };
    const int rc = fastel_chat(e, &msg, 1, &sp, cb, &state);
    if (rc != FASTEL_OK && rc != FASTEL_ERR_CANCELLED) return rc;

    memset(out, 0, sizeof(*out));
    out->n_generated = e->last_generated_tokens > 0 ? e->last_generated_tokens : state.count;
    out->ttft_ms = e->last_first_token_seconds > 0.0
        ? e->last_first_token_seconds * 1000.0
        : state.first_ms;
    if (e->last_decode_tps_exact > 0.0) {
        out->decode_tps = e->last_decode_tps_exact;
    } else {
        out->decode_tps = (state.count > 1 && state.last_ms > state.first_ms)
            ? (state.count - 1) * 1000.0 / (state.last_ms - state.first_ms)
            : 0.0;
    }
    out->n_prompt = e->last_prompt_tokens;
    out->prefill_tps = (e->last_prefill_seconds > 0.0 && e->last_computed_tokens > 0)
        ? static_cast<double>(e->last_computed_tokens) / e->last_prefill_seconds
        : 0.0;
    out->rss_peak_bytes = std::max(e->rss_peak, current_rss_bytes());
    out->hot_hit_rate = 0.0;
    return FASTEL_OK;
}

const char * fastel_last_error(const fastel_engine * e) {
    if (!e || e->last_error.empty()) return nullptr;
    return e->last_error.c_str();
}

int fastel_memory_stats(const fastel_engine * e, fastel_memory * out) {
    if (!e || !out) return FASTEL_ERR_INVALID_ARG;
    memset(out, 0, sizeof(*out));
    out->rss_bytes = current_rss_bytes();
    out->hot_bytes = e->hot_bytes;
    out->hot_experts = e->hot_experts;
    out->hot_hits = e->hot_hits;
    out->hot_misses = e->hot_misses;
    out->flash_read_bytes = e->flash_read_bytes;
    out->ws_limit_bytes = e->ws_limit_bytes;
    return FASTEL_OK;
}

int fastel_device_info(const char * storage_path, fastel_device * out) {
    if (!out) return FASTEL_ERR_INVALID_ARG;
    memset(out, 0, sizeof(*out));

    out->ram_total_bytes = total_ram_bytes();
    out->ram_available_bytes = available_ram_bytes();
    out->cpu_cores = static_cast<int32_t>(std::thread::hardware_concurrency());
    if (out->cpu_cores <= 0) out->cpu_cores = 1;

#if defined(_WIN32)
    out->platform = FASTEL_PLATFORM_WINDOWS;
    SYSTEM_INFO si{};
    GetSystemInfo(&si);
    out->page_size_bytes = static_cast<int32_t>(si.dwPageSize);
#elif defined(__ANDROID__)
    out->platform = FASTEL_PLATFORM_ANDROID;
    out->page_size_bytes = static_cast<int32_t>(sysconf(_SC_PAGESIZE));
    out->sdk_int = android_sdk_int();
#elif defined(__APPLE__)
    out->platform = FASTEL_PLATFORM_MACOS;
    out->page_size_bytes = static_cast<int32_t>(sysconf(_SC_PAGESIZE));
#else
    out->platform = FASTEL_PLATFORM_LINUX;
    out->page_size_bytes = static_cast<int32_t>(sysconf(_SC_PAGESIZE));
#endif

    if (ggml_cpu_has_avx2())    out->features |= FASTEL_FEATURE_AVX2;
    if (ggml_cpu_has_avx512())  out->features |= FASTEL_FEATURE_AVX512;
    if (ggml_cpu_has_dotprod()) out->features |= FASTEL_FEATURE_DOTPROD;
    if (ggml_cpu_has_matmul_int8()) out->features |= FASTEL_FEATURE_I8MM;
    if (ggml_cpu_has_sve())     out->features |= FASTEL_FEATURE_SVE2;

#if defined(__APPLE__)
    out->features |= FASTEL_FEATURE_METAL;
#endif

    if (storage_path) {
        size_t free_bytes = 0;
        if (fastel_storage_free(storage_path, &free_bytes) == FASTEL_OK) {
            out->storage_free_bytes = free_bytes;
        }
    }
    return FASTEL_OK;
}

int fastel_storage_free(const char * path, size_t * out_bytes) {
    if (!path || !out_bytes) return FASTEL_ERR_INVALID_ARG;
    *out_bytes = 0;
#if defined(_WIN32)
    // GetDiskFreeSpaceExW needs a wide string; any path on the volume works.
    wchar_t wide[MAX_PATH * 2];
    const int n = MultiByteToWideChar(CP_UTF8, 0, path, -1, wide,
                                      static_cast<int>(sizeof(wide) / sizeof(wide[0])));
    if (n <= 0) return FASTEL_ERR_IO;
    ULARGE_INTEGER free_for_user{};
    if (!GetDiskFreeSpaceExW(wide, &free_for_user, nullptr, nullptr)) return FASTEL_ERR_IO;
    *out_bytes = static_cast<size_t>(free_for_user.QuadPart);
    return FASTEL_OK;
#elif defined(__linux__) || defined(__ANDROID__) || defined(__APPLE__)
    struct statvfs st{};
    if (statvfs(path, &st) != 0) {
        // Fall back to the parent directory for paths that do not exist yet.
        std::string parent(path);
        const size_t slash = parent.find_last_of('/');
        if (slash == std::string::npos) return FASTEL_ERR_IO;
        parent.resize(slash == 0 ? 1 : slash);
        if (statvfs(parent.c_str(), &st) != 0) return FASTEL_ERR_IO;
    }
    *out_bytes = static_cast<size_t>(st.f_bavail) * static_cast<size_t>(st.f_frsize);
    return FASTEL_OK;
#else
    (void) path;
    return FASTEL_ERR_UNSUPPORTED;
#endif
}

} // extern "C"

#if defined(_MSC_VER)
#  pragma warning(pop)
#elif defined(__GNUC__) || defined(__clang__)
#  pragma GCC diagnostic pop
#endif
