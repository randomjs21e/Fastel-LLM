/*
 * edge0_runtime — low-RAM runtime layer adapted from the Edge0 engine.
 *
 * Source: https://github.com/Edge0-AI/Edge0 (Apache-2.0)
 *   - windows/serve/mem_budget.cc   (hard Windows working-set cap)
 *   - windows/README.md             (tiered memory-budget defaults)
 *
 * FastelCore keeps the same contract: mmap'd model pages are the eviction
 * buffer, and the process working set is capped so cold MoE experts are
 * trimmed instead of accumulating in RAM. The kernel reloads them on demand
 * from the model file, which is exactly the SSD-streaming behaviour Edge0
 * uses for its 8B/35B tiers.
 */
#ifndef FASTEL_EDGE0_RUNTIME_H
#define FASTEL_EDGE0_RUNTIME_H

#include <cstddef>
#include <cstdint>

namespace fastel {

// Physical cores (P-cores + E-cores), not SMT siblings. llama.cpp scales better
// with one thread per physical core than with every logical CPU.
int32_t edge0_physical_cores();

// Edge0-style automatic working-set cap for the current machine.
//
// total_ram / dense_bytes / expert_bytes / kv_bytes are in bytes. MoE models
// are allowed to exceed dense+kv so cold experts stream from disk; dense models
// get enough room to stay fully resident when the device allows it.
size_t edge0_auto_working_set_bytes(size_t total_ram,
                                    size_t dense_bytes,
                                    size_t expert_bytes,
                                    size_t kv_bytes);

// Applies a hard working-set ceiling for this process. Returns true on success.
// `err` (optional) receives a short diagnostic on failure.
bool edge0_apply_working_set_budget(size_t bytes, char * err, size_t err_len);

// Removes a previously applied hard working-set ceiling so the OS manages the
// process working set normally again.
bool edge0_clear_working_set_budget(char * err, size_t err_len);

// Current working-set limit in bytes (0 when unknown/unlimited).
size_t edge0_current_working_set_limit();

// When built with Vulkan on Windows, picks the first discrete GPU (e.g. RTX
// laptop dGPU instead of the Intel iGPU) by setting GGML_VK_VISIBLE_DEVICES
// before ggml's backend registry initializes. No-op otherwise.
void edge0_select_discrete_gpu();

} // namespace fastel

#endif // FASTEL_EDGE0_RUNTIME_H
