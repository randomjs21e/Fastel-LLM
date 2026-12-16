#include "gguf_probe.h"

#include "ggml.h"

#include <algorithm>
#include <cstring>
#include <fstream>
#include <limits>
#include <unordered_map>

namespace fastel {

namespace {

constexpr uint32_t GGUF_MAGIC = 0x46554747u; // "GGUF"
constexpr uint64_t MAX_STRING = 1ull << 26;  // 64 MiB
constexpr uint64_t MAX_ARRAY = 1ull << 28;   // sanity bound
constexpr int MAX_DEPTH = 8;

enum gguf_type : uint32_t {
    GGUF_TYPE_UINT8 = 0,
    GGUF_TYPE_INT8 = 1,
    GGUF_TYPE_UINT16 = 2,
    GGUF_TYPE_INT16 = 3,
    GGUF_TYPE_UINT32 = 4,
    GGUF_TYPE_INT32 = 5,
    GGUF_TYPE_FLOAT32 = 6,
    GGUF_TYPE_BOOL = 7,
    GGUF_TYPE_STRING = 8,
    GGUF_TYPE_ARRAY = 9,
    GGUF_TYPE_UINT64 = 10,
    GGUF_TYPE_INT64 = 11,
    GGUF_TYPE_FLOAT64 = 12,
};

struct Reader {
    std::ifstream f;
    uint64_t size = 0;
    std::string err;

    bool ok() const { return err.empty(); }

    bool need(uint64_t n) {
        if (!ok()) return false;
        const uint64_t pos = static_cast<uint64_t>(f.tellg());
        if (pos > size || n > size - pos) {
            err = "unexpected end of file";
            return false;
        }
        return true;
    }

    bool read_raw(void * dst, uint64_t n) {
        if (!need(n)) return false;
        f.read(static_cast<char *>(dst), static_cast<std::streamsize>(n));
        if (!f) {
            err = "read failed";
            return false;
        }
        return true;
    }

    bool skip(uint64_t n) {
        if (!need(n)) return false;
        f.seekg(static_cast<std::streamoff>(n), std::ios::cur);
        if (!f) {
            err = "seek failed";
            return false;
        }
        return true;
    }

    bool u32(uint32_t * v) { return read_raw(v, sizeof(*v)); }
    bool u64(uint64_t * v) { return read_raw(v, sizeof(*v)); }

    bool str(std::string * out) {
        uint64_t len = 0;
        if (!u64(&len)) return false;
        if (len > MAX_STRING) {
            err = "string too large";
            return false;
        }
        out->resize(static_cast<size_t>(len));
        if (len == 0) return true;
        return read_raw(out->data(), len);
    }

    bool skip_value(uint32_t type, int depth) {
        if (depth > MAX_DEPTH) {
            err = "metadata nesting too deep";
            return false;
        }
        switch (type) {
            case GGUF_TYPE_UINT8:
            case GGUF_TYPE_INT8:
            case GGUF_TYPE_BOOL:   return skip(1);
            case GGUF_TYPE_UINT16:
            case GGUF_TYPE_INT16:  return skip(2);
            case GGUF_TYPE_UINT32:
            case GGUF_TYPE_INT32:
            case GGUF_TYPE_FLOAT32: return skip(4);
            case GGUF_TYPE_UINT64:
            case GGUF_TYPE_INT64:
            case GGUF_TYPE_FLOAT64: return skip(8);
            case GGUF_TYPE_STRING: {
                uint64_t len = 0;
                if (!u64(&len)) return false;
                return skip(len);
            }
            case GGUF_TYPE_ARRAY: {
                uint32_t elem = 0;
                uint64_t count = 0;
                if (!u32(&elem) || !u64(&count)) return false;
                if (count > MAX_ARRAY) {
                    err = "array too large";
                    return false;
                }
                for (uint64_t i = 0; i < count; ++i) {
                    if (!skip_value(elem, depth + 1)) return false;
                }
                return true;
            }
            default:
                err = "unknown metadata type";
                return false;
        }
    }
};

bool read_scalar(Reader & r, uint32_t type, uint64_t * out) {
    switch (type) {
        case GGUF_TYPE_UINT8:  { uint8_t  v; if (!r.read_raw(&v, 1)) return false; *out = v; return true; }
        case GGUF_TYPE_INT8:   { int8_t   v; if (!r.read_raw(&v, 1)) return false; *out = static_cast<uint64_t>(static_cast<int64_t>(v)); return true; }
        case GGUF_TYPE_UINT16: { uint16_t v; if (!r.read_raw(&v, 2)) return false; *out = v; return true; }
        case GGUF_TYPE_INT16:  { int16_t  v; if (!r.read_raw(&v, 2)) return false; *out = static_cast<uint64_t>(static_cast<int64_t>(v)); return true; }
        case GGUF_TYPE_UINT32: { uint32_t v; if (!r.read_raw(&v, 4)) return false; *out = v; return true; }
        case GGUF_TYPE_INT32:  { int32_t  v; if (!r.read_raw(&v, 4)) return false; *out = static_cast<uint64_t>(static_cast<int64_t>(v)); return true; }
        case GGUF_TYPE_BOOL:   { uint8_t  v; if (!r.read_raw(&v, 1)) return false; *out = v; return true; }
        case GGUF_TYPE_UINT64: { uint64_t v; if (!r.read_raw(&v, 8)) return false; *out = v; return true; }
        case GGUF_TYPE_INT64:  { int64_t  v; if (!r.read_raw(&v, 8)) return false; *out = static_cast<uint64_t>(v); return true; }
        default: return false;
    }
}

bool get_int(const std::unordered_map<std::string, uint64_t> & ints,
             const std::string & key, int32_t * out) {
    auto it = ints.find(key);
    if (it == ints.end()) return false;
    *out = static_cast<int32_t>(it->second);
    return true;
}

int32_t infer_layers(const std::vector<GgufTensor> & tensors) {
    int32_t max_layer = -1;
    for (const auto & t : tensors) {
        if (t.name.rfind("blk.", 0) != 0) continue;
        const size_t dot = t.name.find('.', 4);
        if (dot == std::string::npos) continue;
        try {
            const int32_t idx = std::stoi(t.name.substr(4, dot - 4));
            if (idx > max_layer) max_layer = idx;
        } catch (...) {
        }
    }
    return max_layer + 1;
}

} // namespace

bool probe_gguf(const char * path, GgufInfo * out, std::string * err) {
    if (!path || !out) {
        if (err) *err = "invalid argument";
        return false;
    }

    Reader r;
    r.f.open(path, std::ios::binary);
    if (!r.f) {
        if (err) *err = "cannot open model file";
        return false;
    }
    r.f.seekg(0, std::ios::end);
    r.size = static_cast<uint64_t>(r.f.tellg());
    r.f.seekg(0, std::ios::beg);

    uint32_t magic = 0;
    if (!r.u32(&magic) || magic != GGUF_MAGIC) {
        if (err) *err = "not a GGUF file";
        return false;
    }

    GgufInfo info;
    info.file_bytes = r.size;

    if (!r.u32(&info.version)) {
        if (err) *err = r.err;
        return false;
    }
    if (info.version < 2 || info.version > 3) {
        if (err) *err = "unsupported GGUF version";
        return false;
    }
    if (!r.u64(&info.n_tensors) || !r.u64(&info.n_kv)) {
        if (err) *err = r.err;
        return false;
    }

    std::unordered_map<std::string, uint64_t> ints;
    std::unordered_map<std::string, std::string> strs;
    int32_t kv_heads_array_sum = 0;
    int32_t kv_heads_array_max = 0;

    for (uint64_t i = 0; i < info.n_kv; ++i) {
        std::string key;
        uint32_t type = 0;
        if (!r.str(&key) || !r.u32(&type)) {
            if (err) *err = r.err;
            return false;
        }

        if (type == GGUF_TYPE_STRING) {
            std::string value;
            if (!r.str(&value)) {
                if (err) *err = r.err;
                return false;
            }
            if (key == "general.architecture") {
                strs.emplace(key, std::move(value));
            } else if (key == "tokenizer.chat_template") {
                info.has_chat_template = true;
            }
            continue;
        }

        // Hybrid architectures can store attention.head_count_kv as a per-layer
        // array instead of a scalar. Parse it so KV sizing is accurate.
        if (type == GGUF_TYPE_ARRAY) {
            static const char * kKvSuffix = ".attention.head_count_kv";
            const size_t kKvSuffixLen = 24;
            const bool is_kv_heads =
                key.size() >= kKvSuffixLen &&
                key.compare(key.size() - kKvSuffixLen, kKvSuffixLen, kKvSuffix) == 0;
            uint32_t elem = 0;
            uint64_t count = 0;
            if (!r.u32(&elem) || !r.u64(&count)) {
                if (err) *err = r.err;
                return false;
            }
            if (count > MAX_ARRAY) {
                if (err) *err = "array too large";
                return false;
            }
            bool ok = true;
            for (uint64_t k = 0; k < count; ++k) {
                if (is_kv_heads) {
                    uint64_t v = 0;
                    if (read_scalar(r, elem, &v)) {
                        kv_heads_array_sum += static_cast<int32_t>(v);
                        if (static_cast<int32_t>(v) > kv_heads_array_max) {
                            kv_heads_array_max = static_cast<int32_t>(v);
                        }
                        continue;
                    }
                }
                if (!r.skip_value(elem, 1)) {
                    ok = false;
                    break;
                }
            }
            if (!ok) {
                if (err) *err = r.err;
                return false;
            }
            continue;
        }

        uint64_t scalar = 0;
        if (read_scalar(r, type, &scalar)) {
            ints.emplace(key, scalar);
            continue;
        }

        if (!r.skip_value(type, 0)) {
            if (err) *err = r.err;
            return false;
        }
    }

    if (!r.ok()) {
        if (err) *err = r.err;
        return false;
    }

    auto arch_it = strs.find("general.architecture");
    if (arch_it == strs.end()) {
        if (err) *err = "missing general.architecture";
        return false;
    }
    info.arch = arch_it->second;

    const std::string & a = info.arch;
    get_int(ints, a + ".block_count", &info.n_layer);
    get_int(ints, a + ".embedding_length", &info.n_embd);
    get_int(ints, a + ".attention.head_count", &info.n_head);
    get_int(ints, a + ".attention.head_count_kv", &info.n_head_kv);
    get_int(ints, a + ".expert_count", &info.n_expert);
    get_int(ints, a + ".expert_used_count", &info.n_expert_used);
    get_int(ints, a + ".context_length", &info.n_ctx_train);

    if (info.n_head_kv <= 0) {
        info.n_head_kv = kv_heads_array_max > 0 ? kv_heads_array_max : info.n_head;
    }
    if (info.n_layer > 0 && kv_heads_array_sum > 0) {
        info.n_kv_heads_total = kv_heads_array_sum;
    } else {
        info.n_kv_heads_total = info.n_layer * std::max(1, info.n_head_kv);
    }
    if (info.n_ctx_train <= 0) info.n_ctx_train = 4096;

    info.tensors.reserve(static_cast<size_t>(info.n_tensors));
    for (uint64_t i = 0; i < info.n_tensors; ++i) {
        GgufTensor t;
        uint32_t n_dims = 0;
        if (!r.str(&t.name) || !r.u32(&n_dims)) {
            if (err) *err = r.err;
            return false;
        }
        if (n_dims > 8) {
            if (err) *err = "invalid tensor dimensions";
            return false;
        }
        t.ne.resize(n_dims);
        for (uint32_t d = 0; d < n_dims; ++d) {
            if (!r.u64(&t.ne[d])) {
                if (err) *err = r.err;
                return false;
            }
        }
        if (!r.u32(&t.type) || !r.u64(&t.offset)) {
            if (err) *err = r.err;
            return false;
        }

        uint64_t elems = 1;
        for (uint64_t d : t.ne) {
            if (d != 0 && elems > std::numeric_limits<uint64_t>::max() / d) {
                elems = std::numeric_limits<uint64_t>::max();
                break;
            }
            elems *= d;
        }
        const int64_t blck = ggml_blck_size(static_cast<ggml_type>(t.type));
        const int64_t tsize = ggml_type_size(static_cast<ggml_type>(t.type));
        if (blck > 0 && tsize > 0 && elems != std::numeric_limits<uint64_t>::max()) {
            const uint64_t blocks = (elems + static_cast<uint64_t>(blck) - 1) / static_cast<uint64_t>(blck);
            t.nbytes = blocks * static_cast<uint64_t>(tsize);
        }

        const bool is_expert = t.name.find("_exps") != std::string::npos ||
                               t.name.find(".exps") != std::string::npos;
        if (is_expert) {
            info.expert_bytes += t.nbytes;
            info.has_expert_tensors = true;
        } else {
            info.dense_bytes += t.nbytes;
        }

        info.tensors.push_back(std::move(t));
    }

    if (info.n_layer <= 0) info.n_layer = infer_layers(info.tensors);
    if (info.n_expert <= 0 && info.has_expert_tensors) {
        // best-effort: expert tensors are usually [n_embd, n_ff, n_expert]
        for (const auto & t : info.tensors) {
            if (t.name.find("_exps") != std::string::npos && t.ne.size() >= 3) {
                info.n_expert = static_cast<int32_t>(t.ne[2]);
                break;
            }
        }
    }
    if (info.n_expert_used <= 0) info.n_expert_used = info.n_expert > 0 ? 1 : 0;

    *out = std::move(info);
    return true;
}

} // namespace fastel
