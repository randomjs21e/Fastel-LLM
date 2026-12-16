# Can a 10B model run on a 3 GB phone?

Short answer: **not usefully.** It is technically possible to make a 10B model
*start* on a 3 GB phone with aggressive quantisation and flash streaming, but
the experience is not a product.

## The memory math

A 3 GB phone has roughly **1.0–1.5 GB** left for the app after Android, the
launcher and the graphics stack.

| 10B model | Weights | + KV/compute | Verdict on 3 GB |
|---|---|---|---|
| Q4_K_M | ~6.0 GB | ~7 GB | impossible |
| Q2_K | ~3.5 GB | ~4 GB | does not fit |
| IQ2_XXS | ~2.7 GB | ~3.2 GB | still over budget |

Even if the weights are memory-mapped from flash, the KV cache and compute
buffers still need RAM. Android also kills processes that push the device into
swap. The result is an OOM or a 0.1–0.5 tok/s crawl.

## What actually works on low-RAM phones

| RAM | Practical target |
|---|---|
| 3 GB | 0.5–1.5B dense (Q4) or a 1B-active MoE |
| 4 GB | 1–2B dense (Q4) or Fastel LLM 2.3 Lite (1B, Q2/Q4) |
| 6 GB | 3–4B dense (Q4) with a small context |
| 8 GB+ | 4B comfortably, or a 3B-active MoE (e.g. Qwen3-30B-A3B) |
| 12 GB+ | larger MoE with expert streaming |

## Engines that can exceed RAM

* **llama.cpp** — `mmap`, `--n-cpu-moe`, `--override-tensor`, partial GPU
  offload. Runs a model larger than RAM, but throughput collapses.
* **MLC-LLM** — GPU/phone GPU compilation; needs the model to fit VRAM.
* **ONNX Runtime GenAI / ExecuTorch / MediaPipe LLM** — mobile runtimes; same
  RAM limits, better integration.
* **PowerInfer** — exploits activation sparsity; helps dense models, still
  needs the hot weights resident.
* **Fastel** — tiered MoE streaming: dense + hot experts in RAM, cold experts
  streamed from flash. The only sane way to run a *sparse* 10B+ model on a
  phone.

## Real-world examples

People do run 7–8B Q4 models on 4–6 GB phones with llama.cpp at ~1–3 tok/s,
and 30B-A3B MoE models on 8–12 GB phones. A 10B dense model on a 3 GB phone is
a demo, not a usable assistant.

## Recommendation

For a 3 GB phone, ship a **1B dense** model (Fastel LLM 2.3 Lite Q2/Q4) or a
**1B-active MoE**. For a 10B-class experience, target **8 GB+** and use an MoE
checkpoint with Fastel's expert streaming. Do not promise 10B on 3 GB.
