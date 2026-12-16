# FastelCore — tiered expert streaming engine

## 1. The problem

A dense 4B model at Q4 is ~2.5 GB. A 30B-A3B MoE at Q4 is ~18 GB, but only ~3B
parameters are active per token. Phones have 6–12 GB of RAM and 64–512 GB of flash.

Two facts make streaming viable:

1. **Sparsity** — only `top_k` experts per layer are used per token.
2. **Temporal locality** — over a conversation, a small set of experts covers most
   routing decisions (measured 90–99 % hit rates with an LFU/SLRU hot-set).

> **Implemented now:** the Edge0 low-RAM runtime (working-set hard cap over
> mmap'd weights, auto budget, physical-core threading, multi-turn KV prefix
> reuse) and Edge0-8B-A1B Recover-LoRA Q4_K_M are integrated. See
> [edge0-integration.md](edge0-integration.md).

## 2. Memory tiers

```
            ┌────────────────────────────────────────────┐
   Tier 0   │ Dense weights: attention, embeddings, norms │  pinned, always RAM
            │ Router weights · KV cache (q8_0) · buffers  │
            ├────────────────────────────────────────────┤
   Tier 1   │ Hot expert slots (LRU/SLRU, budgeted)       │  anonymous RAM, fast
            ├────────────────────────────────────────────┤
   Tier 2   │ Cold experts — mmap'd GGUF on flash         │  demand-paged / pread
            └────────────────────────────────────────────┘
```

* On Android the GPU shares RAM with the CPU, so a "GPU expert cache" does **not**
  reduce memory. The useful tiers are **RAM vs flash**.
* On desktop with a discrete GPU the same engine adds Tier 1.5: hot experts in VRAM
  (llama.cpp's `--moe-expert-cache`), which we enable when a real GPU is present.

## 3. Phases

### Phase 1 — honest baseline (v0.1)

Use llama.cpp as-is with the right knobs:

* `use_mmap = true` — GGUF pages are file-backed and evictable; the kernel already
  streams cold weights on demand.
* `tensor_buft_overrides` — route `ffn_{up,gate,down}_exps` of MoE layers to the CPU
  buffer (equivalent to `--n-cpu-moe`), so dense layers can use the GPU.
* KV cache `q8_0`, flash attention on, context chosen by the auto-fit budget.
* Measure RSS, page faults and tok/s. **Goal: prove RSS stays under budget while a
  model larger than RAM still answers.**

This alone delivers "not all parameters in RAM" — it is how llama.cpp runs 30B MoE
on 8 GB devices today — but it relies on the OS page cache and is not predictable.

### Phase 2 — Fastel Tiering (v0.2)

Patch llama.cpp with an explicit residency manager:

1. **Expert map.** At load, record for every `(layer, expert)` the file offset and
   byte length of its `ffn_{up,gate,down}_exps` slices (they are contiguous in GGUF).
2. **Route observer.** In the MoE graph build, after the router selects experts,
   call `fastel_expert_touch(layer, ids[], n)`.
3. **Residency manager.**
   * Hot set: per-layer slots, SLRU with a frequency-gated admission filter
     (an expert enters only on its second miss) — protects decode state from
     prefill bursts.
   * Budget: `hot_bytes` computed by auto-fit.
   * Miss: `pread` the expert slices into a slot (async worker), remap ids to slots,
     run the normal `MUL_MAT_ID` against the compact pool.
   * Evict: free the slot; optionally `madvise(MADV_DONTNEED)` the mmap range.
4. **Prefetch.** Router probabilities are known before the expert matmuls in the same
   layer; issue `posix_fadvise(WILLNEED)` / async reads for the top-k misses.
   Next-layer prediction (per-session transition table) is a stretch goal.
5. **Prefill bypass.** Any batch that can touch more distinct experts than the pool
   has slots uses the stock path, so prefill never thrashes the hot set.
6. **Per-session hot list.** Persist expert frequency per model; pre-warm the pool on
   load. Measurements show per-session lists transfer much better than generic ones.

### Phase 3 — desktop acceleration

* Vulkan / Metal / CUDA backends selected per platform.
* `--moe-expert-cache N` for discrete GPUs (VRAM hot experts).
* Split mode: dense on GPU, experts on CPU, when VRAM is tight.
* Same auto-fit, different constants (PCIe bandwidth instead of flash).

## 4. Auto-fit

Inputs: GGUF tensor table (exact bytes per tensor), device profile, user budget.

```
budget        = min(free_ram * 0.75, device_cap)
dense_bytes   = Σ non-expert tensors
expert_bytes  = Σ ffn_*_exps tensors
kv_bytes(ctx) = n_layer * ctx * n_head_kv * head_dim * 2 * kv_type_size
compute_bytes ≈ 256–512 MB (empirical, per backend)
hot_budget    = budget - dense_bytes - kv_bytes - compute_bytes
```

Choose the largest context in `{2048, 4096, 8192, 16384, 32768}` that keeps
`hot_budget ≥ 2 × top_k × expert_size` (below that, streaming is a cache-miss storm).
Then:

* `hot_budget ≥ expert_bytes` → **full residency** (fastest, no streaming).
* otherwise → **streaming**, `n_cpu_moe = n_layer`, hot pool sized to `hot_budget`.

Verdicts shown in the UI:

| Verdict | Condition | Meaning |
|---|---|---|
| Rahat / Comfortable | full model fits | loads once, fastest |
| Yaxşı / Good | hot pool ≥ 50 % of experts | 5–15 tok/s typical |
| Sərhəd / Borderline | 20–50 % | usable for short chats, prefill slow |
| Uyğun deyil / Unsupported | dense alone > budget | refuse to install |

## 5. Why not just mmap?

mmap is necessary but not sufficient:

* The OS decides what stays resident; Android's low-memory killer and page-cache
  reclaim are not under our control.
* A prefill burst touches nearly every expert and evicts the decode hot-set.
* We cannot prefetch intelligently without knowing the router output.
* RSS accounting is fuzzy; a hard `hot_bytes` cap is predictable and testable.

The explicit manager gives a **hard memory ceiling** and **measurable hit rate**,
which is what a phone app needs.

## 6. Metrics we will report

* time-to-first-token, decode tok/s (p50/p95), prefill tok/s
* RSS peak, hot-set hit rate, flash bytes read per token
* thermal sustained tok/s after 5 minutes
* quality guard: identical outputs vs stock llama.cpp at temperature 0

## 7. Risks

| Risk | Mitigation |
|---|---|
| Flash latency makes streaming slower than just using a smaller model | UI shows estimated tok/s; recommend smaller model when streaming wins by < 2× |
| Android kills the app under memory pressure | hard budget, `onTrimMemory` handling, load model in a foreground service |
| Patch drift with upstream llama.cpp | keep the patch small and behind a CMake flag; CI rebases weekly |
| Quantization quality loss on experts | default Q4_K_M; allow Q6_K for devices with headroom |
| Thermal throttling | sustained benchmark, not burst |

## 8. Reference work

* PowerInfer-2 (arXiv 2406.06282) — neuron/expert clustering on smartphones.
* llama.cpp issue #20757 — two-tier GPU+RAM expert cache, measured hit rates.
* Quick.AI / NNTrainer — 30B MoE in ~1.3 GB RAM via expert streaming.
* Gemma 3n PLE — per-layer embeddings for low-RAM inference.
