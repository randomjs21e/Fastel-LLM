#ifndef FASTEL_GGUF_PROBE_H
#define FASTEL_GGUF_PROBE_H

#include <cstdint>
#include <string>
#include <vector>

namespace fastel {

struct GgufTensor {
    std::string name;
    uint32_t type = 0;
    uint64_t offset = 0;
    std::vector<uint64_t> ne;
    uint64_t nbytes = 0;
};

struct GgufInfo {
    uint32_t version = 0;
    uint64_t n_tensors = 0;
    uint64_t n_kv = 0;
    uint64_t file_bytes = 0;

    std::string arch;
    int32_t n_layer = 0;
    int32_t n_embd = 0;
    int32_t n_head = 0;
    int32_t n_head_kv = 0;
    int32_t n_expert = 0;
    int32_t n_expert_used = 0;
    int32_t n_ctx_train = 0;
    // Per-layer sum of attention KV heads. Hybrid models (e.g. bailingmoe3)
    // store head_count_kv as an array where most layers are linear attention
    // and only a few have KV heads; summing gives the exact KV footprint.
    int32_t n_kv_heads_total = 0;

    uint64_t dense_bytes = 0;
    uint64_t expert_bytes = 0;
    bool has_chat_template = false;
    bool has_expert_tensors = false;

    std::vector<GgufTensor> tensors;
};

// Reads only the GGUF header (metadata + tensor table). Does not touch weights.
// Returns false and fills `err` on malformed or unreadable files.
bool probe_gguf(const char * path, GgufInfo * out, std::string * err);

} // namespace fastel

#endif // FASTEL_GGUF_PROBE_H
