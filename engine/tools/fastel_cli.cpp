// fastel_cli — development harness for FastelCore.
//
// Deliberately dependency-free (no CLI11, no llama.cpp common) so it can be
// built on every target and shipped as a smoke-test binary.
//
//   fastel_cli probe  <model.gguf>
//   fastel_cli plan   <model.gguf> [--ctx N] [--kv f16|q8_0|q4_0] [--cpu-moe N]
//   fastel_cli chat   <model.gguf> [--prompt TEXT] [--tokens N] [--temp F]
//   fastel_cli bench  <model.gguf> [--tokens N]

#include "fastel.h"

#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

#ifdef _WIN32
#include <windows.h>
#include <shellapi.h>
#endif

namespace {

#ifdef _WIN32
std::vector<std::string> utf8_argv() {
    std::vector<std::string> out;
    int wargc = 0;
    LPWSTR * wargv = CommandLineToArgvW(GetCommandLineW(), &wargc);
    if (!wargv) return out;
    for (int i = 0; i < wargc; ++i) {
        const int n = WideCharToMultiByte(CP_UTF8, 0, wargv[i], -1, nullptr, 0, nullptr, nullptr);
        std::string s(n > 1 ? n - 1 : 0, '\0');
        if (n > 1) WideCharToMultiByte(CP_UTF8, 0, wargv[i], -1, s.data(), n, nullptr, nullptr);
        out.push_back(std::move(s));
    }
    LocalFree(wargv);
    return out;
}
#endif

void cli_log(int32_t level, const char * msg, void * user);


double now_ms() {
    using namespace std::chrono;
    return duration<double, std::milli>(steady_clock::now().time_since_epoch()).count();
}

const char * human(size_t bytes, char * buf, size_t buflen) {
    const double gb = static_cast<double>(bytes) / (1024.0 * 1024.0 * 1024.0);
    if (gb >= 1.0) {
        std::snprintf(buf, buflen, "%.2f GB", gb);
    } else {
        std::snprintf(buf, buflen, "%.0f MB", static_cast<double>(bytes) / (1024.0 * 1024.0));
    }
    return buf;
}

void print_probe(const fastel_model_info & m) {
    char a[32], b[32], c[32];
    std::printf("arch              %s\n", m.arch);
    std::printf("layers            %d\n", m.n_layer);
    std::printf("embd / heads      %d / %d (kv %d)\n", m.n_embd, m.n_head, m.n_head_kv);
    std::printf("experts           %d (top-%d)\n", m.n_expert, m.n_expert_used);
    std::printf("train context     %d\n", m.n_ctx_train);
    std::printf("file size         %s\n", human(m.file_bytes, a, sizeof(a)));
    std::printf("dense weights     %s\n", human(m.dense_bytes, b, sizeof(b)));
    std::printf("expert weights    %s\n", human(m.expert_bytes, c, sizeof(c)));
    if (m.expert_bytes > 0) {
        const double share = 100.0 * static_cast<double>(m.expert_bytes) /
                             static_cast<double>(m.dense_bytes + m.expert_bytes);
        std::printf("expert share      %.1f%% of weights\n", share);
    }
}

int cmd_probe(const char * path) {
    fastel_model_info info{};
    const double t0 = now_ms();
    const int rc = fastel_probe(path, &info);
    const double dt = now_ms() - t0;
    if (rc != FASTEL_OK) {
        std::fprintf(stderr, "probe failed: %d\n", rc);
        return 1;
    }
    print_probe(info);
    std::printf("probe time        %.1f ms (header only)\n", dt);
    return 0;
}

int cmd_plan(const char * path, fastel_config cfg) {
    fastel_model_info info{};
    const int rc = fastel_plan(path, &cfg, &info);
    if (rc != FASTEL_OK && rc != FASTEL_ERR_OOM) {
        std::fprintf(stderr, "plan failed: %d\n", rc);
        return 1;
    }
    char a[32], b[32];
    print_probe(info);
    std::printf("--- plan ---\n");
    std::printf("verdict           %s\n", rc == FASTEL_OK ? "fits" : "does not fit");
    std::printf("context           %d\n", info.n_ctx);
    std::printf("gpu layers        %d\n", info.n_gpu_layers);
    std::printf("cpu-moe layers    %d\n", info.n_cpu_moe);
    std::printf("hot expert budget %s\n", human(info.hot_expert_bytes, a, sizeof(a)));
    std::printf("full residency    %s\n", info.full_residency ? "yes" : "no (streaming)");
    if (!info.full_residency && info.expert_bytes > 0) {
        std::printf("cold each turn    <= %s\n",
                    human(info.expert_bytes - info.hot_expert_bytes, b, sizeof(b)));
    }
    return rc == FASTEL_OK ? 0 : 2;
}

int cmd_chat(const char * path, fastel_config cfg, const char * prompt,
             int32_t max_tokens, float temp, bool multi_turn = false,
             const char * sys_prompt = nullptr, float repeat_penalty = 1.1f,
             const char * draft_path = nullptr, int32_t draft_max = 4) {
    fastel_engine * e = fastel_create(&cfg, cli_log, nullptr);
    if (!e) {
        std::fprintf(stderr, "create failed\n");
        return 1;
    }
    const double t0 = now_ms();
    if (fastel_load(e, path) != FASTEL_OK) {
        std::fprintf(stderr, "load failed: %s\n", fastel_last_error(e) ? fastel_last_error(e) : "?");
        fastel_destroy(e);
        return 1;
    }
    if (draft_path && draft_path[0]) {
        if (fastel_set_draft_model(e, draft_path, draft_max) != FASTEL_OK) {
            std::fprintf(stderr, "draft load failed: %s\n", fastel_last_error(e));
            fastel_destroy(e);
            return 1;
        }
    }
    std::printf("loaded in %.0f ms\n\n", now_ms() - t0);

    const fastel_message msgs[] = {
        { "system", sys_prompt ? sys_prompt : "" },
        { "user", prompt },
    };
    const int32_t n_msgs = sys_prompt ? 2 : 1;
    fastel_sampling sp{};
    sp.temperature = temp;
    sp.top_k = 40;
    sp.top_p = 0.95f;
    sp.min_p = 0.05f;
    sp.repeat_penalty = repeat_penalty;
    sp.max_tokens = max_tokens;
    sp.seed = 1234;

    const double t1 = now_ms();
    struct stream_state {
        double t_start;
        double first_ms = 0.0;
        int32_t count = 0;
        std::string * reply = nullptr;
    } st{ t1, 0.0, 0, nullptr };
    std::string reply;
    st.reply = &reply;

    const int rc = fastel_chat(e, msgs + (sys_prompt ? 0 : 1), n_msgs, &sp,
        [](const char * piece, int32_t len, void * user) -> int {
            auto * s = static_cast<stream_state *>(user);
            std::fwrite(piece, 1, static_cast<size_t>(len), stdout);
            std::fflush(stdout);
            if (s->reply) s->reply->append(piece, static_cast<size_t>(len));
            if (s->count == 0) s->first_ms = now_ms() - s->t_start;
            ++s->count;
            return 0;
        },
        &st);
    const double total = now_ms() - t1;
    const double decode_ms = total - st.first_ms;
    std::printf("\n\n--- %d tokens in %.0f ms (ttft %.0f ms, %.1f tok/s) ---\n",
                st.count, total, st.first_ms,
                (st.count > 1 && decode_ms > 0.0) ? (st.count - 1) * 1000.0 / decode_ms : 0.0);
    if (rc != FASTEL_OK) std::fprintf(stderr, "chat rc=%d\n", rc);

    if (rc == FASTEL_OK && multi_turn) {
        const fastel_message msgs2[] = {
            { "system", sys_prompt ? sys_prompt : "" },
            { "user", prompt },
            { "assistant", reply.c_str() },
            { "user", "Continue with one more short sentence." },
        };
        std::printf("\n--- turn 2 (KV prefix reuse) ---\n");
        const double t2 = now_ms();
        stream_state st2{ t2, 0.0, 0, nullptr };
        const int32_t base = sys_prompt ? 0 : 1;
        const int rc2 = fastel_chat(e, msgs2 + base, 4 - base, &sp,
            [](const char * piece, int32_t len, void * user) -> int {
                auto * s = static_cast<stream_state *>(user);
                std::fwrite(piece, 1, static_cast<size_t>(len), stdout);
                std::fflush(stdout);
                if (s->count == 0) s->first_ms = now_ms() - s->t_start;
                ++s->count;
                return 0;
            },
            &st2);
        const double total2 = now_ms() - t2;
        const double decode2 = total2 - st2.first_ms;
        std::printf("\n\n--- turn 2: %d tokens in %.0f ms (ttft %.0f ms, %.1f tok/s) ---\n",
                    st2.count, total2, st2.first_ms,
                    (st2.count > 1 && decode2 > 0.0) ? (st2.count - 1) * 1000.0 / decode2 : 0.0);
        if (rc2 != FASTEL_OK) std::fprintf(stderr, "chat turn 2 rc=%d\n", rc2);
    }
    fastel_destroy(e);
    return rc == FASTEL_OK ? 0 : 1;
}

void cli_log(int32_t level, const char * msg, void *) {
    if (level >= FASTEL_LOG_WARN || (msg && (std::strstr(msg, "MoE VRAM cache") != nullptr || std::strstr(msg, "spec:") != nullptr || std::strstr(msg, "draft model active") != nullptr || std::strstr(msg, "KV snapshot") != nullptr))) {
        std::fprintf(stderr, "[fastel] %s\n", msg);
    }
}

int cmd_bench(const char * path, fastel_config cfg, int32_t n_predict, const char * draft_path = nullptr, int32_t draft_max = 4) {
    fastel_engine * e = fastel_create(&cfg, cli_log, nullptr);
    if (!e) return 1;
    if (fastel_load(e, path) != FASTEL_OK) {
        std::fprintf(stderr, "load failed: %s\n", fastel_last_error(e) ? fastel_last_error(e) : "?");
        fastel_destroy(e);
        return 1;
    }
    if (draft_path && draft_path[0]) {
        if (fastel_set_draft_model(e, draft_path, draft_max) != FASTEL_OK) {
            std::fprintf(stderr, "draft load failed: %s\n", fastel_last_error(e));
            fastel_destroy(e);
            return 1;
        }
    }
    fastel_bench b{};
    if (fastel_benchmark(e, n_predict, &b) != FASTEL_OK) {
        std::fprintf(stderr, "bench failed: %s\n", fastel_last_error(e) ? fastel_last_error(e) : "?");
        fastel_destroy(e);
        return 1;
    }
    char a[32];
    std::printf("generated         %d tokens\n", b.n_generated);
    std::printf("time to 1st token %.0f ms\n", b.ttft_ms);
    std::printf("decode            %.2f tok/s\n", b.decode_tps);
    std::printf("prefill           %.2f tok/s\n", b.prefill_tps);
    std::printf("peak rss          %s\n", human(b.rss_peak_bytes, a, sizeof(a)));

    fastel_memory mem{};
    if (fastel_memory_stats(e, &mem) == FASTEL_OK) {
        std::printf("resident          %s\n", human(mem.rss_bytes, a, sizeof(a)));
        std::printf("hot pool          %s\n", human(mem.hot_bytes, a, sizeof(a)));
        if (mem.ws_limit_bytes > 0) {
            std::printf("working-set cap   %s\n", human(mem.ws_limit_bytes, a, sizeof(a)));
        }
    }
    fastel_destroy(e);
    return 0;
}

void usage() {
    std::printf(
        "fastel_cli %s\n"
        "usage:\n"
        "  fastel_cli probe <model.gguf>\n"
        "  fastel_cli plan  <model.gguf> [--ctx N] [--kv f16|q8_0|q4_0] [--cpu-moe N] [--mem-mb N]\n"
        "  fastel_cli chat  <model.gguf> [--prompt TEXT] [--tokens N] [--temp F] [--repeat F] [--ctx N] [--mem-mb N]\n"
        "  fastel_cli bench <model.gguf> [--tokens N] [--ctx N] [--mem-mb N] [--ngl N|--cpu] [--cpu-moe N]\n"
        "                  [--kv auto|f16|q8_0|q4_0] [--moe-cache-mb N|-1] [--moe-cpu-share F] [--spec N] [--fa auto|on|off]\n"
        "                  [--draft <gguf>] [--draft-max N] (lossless draft-model speculative decode, works for chat too)\n",
        fastel_version());
}

} // namespace

int run_main(int argc, char ** argv) {
    if (argc < 3) {
        usage();
        return 2;
    }

    const std::string cmd = argv[1];
    const char * path = argv[2];

    fastel_config cfg{};
    cfg.abi_version = FASTEL_ABI_VERSION;
    cfg.kv_type = FASTEL_KV_AUTO;
    cfg.n_gpu_layers = -1;
    cfg.n_cpu_moe = -1;
    cfg.flash_attn = -1;
    cfg.use_mmap = 1;
    cfg.seed = 1234;
    cfg.memory_budget_mb = 0;   // auto (only extreme RAM pressure)
    cfg.moe_cache_mb = 0;       // auto MoE VRAM cache for host experts
    cfg.moe_cache_cpu_share = 0.0f;
    cfg.spec_ngram = 0;         // off unless --spec N
    cfg.reuse_cache = 1;        // multi-turn KV prefix reuse
    cfg.thinking = 0;           // off by default for low latency

    const char * prompt = "Hello! Introduce yourself in one short sentence.";
    const char * sys_prompt = nullptr;
    int32_t tokens = 128;
    float temp = 0.7f;
    float repeat_penalty = 1.1f;
    bool multi_turn = false;
    const char * draft_path = nullptr;
    int32_t draft_max = 4;

    for (int i = 3; i < argc; ++i) {
        const std::string a = argv[i];
        auto next = [&](const char * name) -> const char * {
            if (i + 1 >= argc) {
                std::fprintf(stderr, "%s needs a value\n", name);
                std::exit(2);
            }
            return argv[++i];
        };
        if (a == "--ctx") cfg.n_ctx = std::atoi(next("--ctx"));
        else if (a == "--cpu-moe") cfg.n_cpu_moe = std::atoi(next("--cpu-moe"));
        else if (a == "--ngl") cfg.n_gpu_layers = std::atoi(next("--ngl"));
        else if (a == "--cpu") cfg.n_gpu_layers = 0;
        else if (a == "--tokens") tokens = std::atoi(next("--tokens"));
        else if (a == "--temp") temp = static_cast<float>(std::atof(next("--temp")));
        else if (a == "--repeat") repeat_penalty = static_cast<float>(std::atof(next("--repeat")));
        else if (a == "--prompt") prompt = next("--prompt");
        else if (a == "--system") sys_prompt = next("--system");
        else if (a == "--mem-mb") cfg.memory_budget_mb = std::atoi(next("--mem-mb"));
        else if (a == "--no-budget") cfg.memory_budget_mb = -1;
        else if (a == "--no-reuse") cfg.reuse_cache = 0;
        else if (a == "--thinking") cfg.thinking = 1;
        else if (a == "--multi") multi_turn = true;
        else if (a == "--threads") cfg.n_threads = std::atoi(next("--threads"));
        else if (a == "--moe-cache-mb") cfg.moe_cache_mb = std::atoi(next("--moe-cache-mb"));
        else if (a == "--moe-cpu-share") cfg.moe_cache_cpu_share = static_cast<float>(std::atof(next("--moe-cpu-share")));
        else if (a == "--spec") cfg.spec_ngram = std::atoi(next("--spec"));
        else if (a == "--draft") draft_path = next("--draft");
        else if (a == "--draft-max") draft_max = std::atoi(next("--draft-max"));
        else if (a == "--fa") {
            const std::string v = next("--fa");
            cfg.flash_attn = v == "on" ? 1 : v == "off" ? 0 : -1;
        }
        else if (a == "--kv") {
            const std::string v = next("--kv");
            cfg.kv_type = v == "f16" ? FASTEL_KV_F16
                       : v == "q4_0" ? FASTEL_KV_Q4_0
                       : v == "q8_0" ? FASTEL_KV_Q8_0
                       : FASTEL_KV_AUTO;
        } else {
            std::fprintf(stderr, "unknown option: %s\n", a.c_str());
            return 2;
        }
    }

    if (cmd == "probe") return cmd_probe(path);
    if (cmd == "plan") return cmd_plan(path, cfg);
    if (cmd == "chat") return cmd_chat(path, cfg, prompt, tokens, temp, multi_turn, sys_prompt, repeat_penalty, draft_path, draft_max);
    if (cmd == "bench") return cmd_bench(path, cfg, tokens, draft_path, draft_max);

    usage();
    return 2;
}

int main(int argc, char ** argv) {
#ifdef _WIN32
    auto u8 = utf8_argv();
    std::vector<char *> ptrs;
    ptrs.reserve(u8.size() + 1);
    for (auto & s : u8) ptrs.push_back(s.data());
    ptrs.push_back(nullptr);
    return run_main(static_cast<int>(u8.size()), ptrs.data());
#else
    return run_main(argc, argv);
#endif
}
