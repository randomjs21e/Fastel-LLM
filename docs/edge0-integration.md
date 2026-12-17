# Edge0-8B integration (engine + model)

Fastel now ships the **Edge0-8B-A1B-preview** 8B sparse MoE checkpoint and the
low-RAM runtime pieces from the Edge0 engine, wired through the same
`fastel_core` C ABI used by the Flutter app.

## What was researched

Upstream repository: `github.com/Edge0-AI/Edge0` (engine Apache-2.0, model
Apache-2.0, base checkpoint `inclusionAI/Ling-3.0-tiny-base`).

| Finding | Detail |
|---|---|
| Model | `Edge0/Edge0-8B-A1B-preview`: 24 layers, 128 routed experts, top-8, ~7.9B total / ~1.2B active, 4-bit |
| Native engine today | `edge0-infer` (GGML-based) currently implements `edge0-35b`; native support for `edge0-8b` is still on the roadmap |
| Previous release | `pre-edge0-infer` shipped an 8B path (MLX / patched llama.cpp Windows engine with `-cmoe`, `--mem-budget-mb`, `--pool-mb`) |
| Low-RAM mechanism | mmap'd expert weights streamed from disk; Windows working-set hard cap evicts cold expert pages; prerouter prefetch overlaps next-token expert loads |
| Exact-router GGUF | `Proairos/Edge0-8B-A1B-preview-AideMemo-GGUF` merges the Recover-LoRA into the base and exports Q4_K_M (`edge0-recover-q4_k_m.gguf`, 4,823,894,848 bytes, 4.49 GiB ≈ 4.82 GB decimal, SHA-256 `e9f9d7f9…5edc`), for llama.cpp (`bailingmoe3`) |

Because `edge0-infer` does not yet ship the 8B model implementation, Fastel
integrates the Edge0 **runtime contract** into FastelCore over llama.cpp and
uses the Edge0-8B Recover-LoRA GGUF as the model artifact. When upstream
`edge0-8b` lands in `edge0-infer`, it can replace the backend behind the same
C ABI without touching the Flutter app.

## What is integrated

### Engine (`engine/src/edge0_runtime.*`, `engine/src/fastel.cpp`)

1. **Edge0 working-set hard cap** — adapted from Edge0
   `windows/serve/mem_budget.cc`. `SetProcessWorkingSetSizeEx` sets a hard
   maximum working set (soft floor 12.5%) before the model is loaded. With
   mmap'd weights the OS trims cold expert pages instead of holding the whole
   4.82 GB (4.49 GiB) file in RAM; the next token faults them back from disk on demand.
2. **Auto working-set budget** — `edge0_auto_working_set_bytes` picks a tier
   from physical RAM (1 GB on small devices, 1.5 GB on 8 GB, 2 GB on 12–16 GB,
   2.5–3 GB on larger machines), never below dense weights + KV + scratch.
   Override with `EngineConfig.memoryBudgetMb` (`0` auto, `-1` off, `N` MB).
3. **Physical-core threading** — one worker thread per physical core (P + E
   cores), capped at 12, instead of every SMT sibling.
4. **Multi-turn KV prefix reuse** — the previous turn's KV state is kept; the
   next turn truncates to the common token prefix with `llama_memory_seq_rm`
   and evaluates only the new suffix (with clean-prefill fallback for hybrid
   models if truncation fails).
5. **Hybrid KV sizing** — GGUF probe now reads per-layer `head_count_kv`
   arrays (bailingmoe3 stores 0 for KDA/linear layers and 1 for MLA layers), so
   auto-fit does not over-count KV memory.
6. **Low-latency defaults** — 8K auto-fit context cap, q8_0 KV, mmap, flash
   attention auto; for Bailing V3 templates `detailed thinking off` is injected
   unless `EngineConfig.thinking` is `1` (`-1` keeps the model default).
7. **Telemetry** — `fastel_memory.ws_limit_bytes` reports the effective
   working-set cap alongside RSS.

### App (v0.3.0)

- Rebuilt the UI around a clean monochrome black theme: slim sidebar with
  Söhbət / Modellər / Benchmark / Ayarlar, welcome/onboarding device scan,
  GPT-style chat, model cards and a dedicated benchmark tab.
- **Recommended library** (`core/device_advisor.dart`): 12 curated Q4_K_M
  models — featured Gemma 3 4B (4 GB RAM+), Qwen3-4B-Instruct-2507 (6 GB+),
  Edge0-8B-A1B (8 GB+, low-RAM MoE) and Qwen3-30B-A3B-abliterated (12 GB+ /
  20 GB storage); uncensored variants Qwen2.5-1.5B, Qwen3-4B-2507, Gemma 3 4B,
  Qwen3-8B-abliterated-v2 and Qwen3-30B-A3B; plus Qwen2.5-1.5B-Instruct,
  Turkish-Llama-8B-Instruct and our optional Fastel LLM 2.3 Lite. The app reads
  RAM, free storage and CPU cores, recommends one model (Android stays on dense
  4B unless RAM ≥ 12 GB; Windows only picks the 30B MoE with ≥ 20 GB free) and
  explains in plain language which models will run comfortably, slowly or not
  at all. The library has language (AZ/TR/RU/EN), uncensored and device-fit
  filters, shows Hugging Face repo IDs, and every card reports language,
  license, size and uncensored/MoE badges.
- Model cards show size, RAM requirement, estimated tok/s, verdict, and offer
  one-click load or one-click Hugging Face download (resumable). Models already
  in the models folder are listed automatically.
- Benchmark tab runs a live 32-token benchmark on the loaded model, persists
  history to `benchmarks.json`, and shows the measured reference table.
- RAM budget (Auto / 1.5 GB / 2 GB / 3 GB / Unlimited), context length and
  temperature are exposed in Settings.
- v0.3 adds a stronger task-focused system prompt (Azerbaijani output, cüt/tək
  disambiguation, code/math rules) with automatic migration of old settings,
  and **Agent mode**: local desktop tools (`system_info`, `list_dir`,
  `read_file`, sandboxed `write_file`, `run_python` with 20 s timeout) wired
  through a bounded JSON tool loop plus deterministic shortcuts for common
  local commands.
- GPU: when built with the LunarG Vulkan SDK (`VULKAN_SDK` set at build time),
  `n_gpu_layers=-1` now auto-offloads to an available GPU backend instead of
  falling back to CPU. On the RTX 4060 test machine this reaches 40.6 tok/s
  for Edge0-8B (auto 2 GB cap) and 41.7 tok/s for Gemma 3 4B (43.2 tok/s at
  2 GB cap).

## Measured on this machine

Intel Core i7-13620H (10 physical cores), 16 GB RAM, Windows, RTX 4060 Laptop 8 GB (Vulkan) with CPU fallback;
`fastel_cli bench`, context 4096, 48 generated tokens, 2 runs averaged per row.
Full double-run tables are in [benchmarks/REPORT.md](../benchmarks/REPORT.md).
Selected CPU rows:

| Configuration | Peak RSS | Decode (2-run mean) | Prefill |
|---|---:|---:|---:|
| Edge0 auto budget (2.00 GB cap) | **2.00 GB** | **19.76 tok/s** | NA |
| Explicit 1.5 GB cap | 1.50 GB | 13.43 tok/s | NA |
| 2.5 GB cap | 2.50 GB | 19.34 tok/s | NA |
| 3 GB cap | 2.92 GB | 24.01 tok/s | NA |
| No budget | 2.92 GB | 29.30 tok/s | NA |
| 2 GB cap, ctx 8192 | 2.00 GB | 18.98 tok/s | NA |

Multi-turn chat with the cap enabled: turn 1 TTFT 3.88 s, turn 2 TTFT 0.94 s
(KV prefix reuse) on a short arithmetic prompt.

## Try it from the CLI

```powershell
# probe / plan
fastel_cli.exe probe %APPDATA%\Fastel\models\edge0-recover-q4_k_m.gguf
fastel_cli.exe plan  %APPDATA%\Fastel\models\edge0-recover-q4_k_m.gguf

# bench with the Edge0 auto budget
fastel_cli.exe bench %APPDATA%\Fastel\models\edge0-recover-q4_k_m.gguf --ctx 4096 --tokens 48

# two-turn chat
fastel_cli.exe chat  %APPDATA%\Fastel\models\edge0-recover-q4_k_m.gguf --tokens 32 --multi --prompt "Hi"
```

## Notes and limitations

- The community GGUF merges Recover-LoRA and keeps the exact router; it does
  **not** include Edge0's prerouter or its explicit expert pool, and is not
  bit-exact with the MLX Edge0 engine. Quality/speed claims for the official
  edge0 engine do not transfer 1:1.
- First load takes ~35–45 s on this machine (mmap/repack of the 4.49 GiB / 4.82 GB GGUF);
  generation afterwards is warm.
- The Edge0-8B model is strongest in Chinese/English; Azerbaijani answers work
  but may mix Turkish vocabulary (base-model limitation).
- The hard working-set cap is Windows-specific; Linux/Android rely on mmap
  reclaim (and the app/OS memory cgroup) for now.
- Attribution: Edge0 engine is Apache-2.0. The adapted working-set logic is
  documented in `engine/THIRD_PARTY_NOTICES.md`.
