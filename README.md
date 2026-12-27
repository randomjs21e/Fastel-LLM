# Fastel LLM

> **License (Source-Available — Testing Only):** Public for hackathon judging, code review and independent testing only. Downloading and running to test/verify results is allowed; redistributing, publishing, copying into other projects, or commercial use is prohibited without written permission. See [LICENSE](LICENSE).
>
> **Lisenziya:** Kompüterə yükləyib test etmək və nəticələrin doğruluğunu yoxlamaq olar; paylaşmaq, yayımlamaq, kopyalayıb başqa layihədə və ya kommersiya məqsədilə istifadə etmək qadağandır. Bax: [LICENSE](LICENSE).


**Local AI that fits in your pocket — and on your desk.**

Fastel LLM is a cross-platform on-device LLM app for **Android, Windows, macOS and Linux**.
It downloads GGUF models from Hugging Face and runs them fully offline. On
Windows, mmap'd weights plus an optional hard working-set cap let cold pages be
evicted and faulted back from disk on demand; an explicit hot-expert pool is
still on the roadmap.

> Status: **v0.3.0** — working local chat, model hub, benchmarks, Agent mode and
> Edge0-8B runtime with Vulkan GPU offload. See [docs/roadmap.md](docs/roadmap.md).

---

## Why Fastel?

| Problem | Fastel's answer |
|---|---|
| Phones have 6–12 GB RAM, big MoE models need 16–30 GB | mmap'd weights + optional Windows working-set cap evict cold pages and stream them back from disk on demand (hot-expert pool planned) |
| Model stores show hundreds of models, most won't run | Engine-aware catalog: every model is scored against **your** device |
| "Offline" apps still phone home | 100 % local inference after download; no telemetry |
| Desktop and mobile are separate products | One Flutter UI + one C++ engine for all four platforms |
| Generic models, generic answers | 12 curated models across 1.5B–30B: Qwen, Gemma, Edge0 and Turkish-Llama **plus uncensored (abliterated) variants**, and our own **Fastel LLM 2.3 Lite** |

---

## Architecture at a glance

```
┌──────────────────────────────────────────────────────────────┐
│ Flutter UI (Android · Windows · macOS · Linux)               │
│  Onboarding · Model Hub · Chat · Settings · Benchmarks       │
├──────────────────────────────────────────────────────────────┤
│ Dart services                                                │
│  ModelCatalog (HF API + GGUF probe + compatibility score)    │
│  DownloadManager (resumable) · DeviceProfile                 │
│  AppSettings · Benchmarks · Agent tools                      │
├──────────────────────────────────────────────────────────────┤
│ FastelCore — C ABI over llama.cpp (dart:ffi)                 │
│  auto-fit · chat template · sampling · streaming callbacks   │
│  mmap weights + optional Windows working-set cap             │
└──────────────────────────────────────────────────────────────┘
```

* **UI:** Flutter 3.50+ (single codebase, four targets)
* **Engine:** llama.cpp (vendored) + `libfastelcore` C wrapper
* **Bridge:** `dart:ffi` with a long-lived inference isolate
* **Models:** 12 curated models (dense 1.5B–8B Qwen/Gemma/Llama, Edge0-8B MoE, Qwen3-30B-A3B MoE, uncensored abliterated variants, our own Fastel LLM 2.3 Lite); any engine-compatible GGUF (Q4_K_M / Q4_0 / Q6_K / IQ-quants)

Read more: [architecture](docs/architecture.md) · [engine](docs/engine.md) ·
[model compatibility](docs/model-compatibility.md) · [branding](docs/branding.md).

---

## Repository layout

```
app/                 Flutter application (UI + Dart services)
engine/              C/C++ engine wrapper + CMake build
  include/           public C ABI (fastel.h)
  src/               implementation
  third_party/       llama.cpp (git submodule)
packages/fastel_core Dart FFI bindings + type definitions
docs/                architecture, engine, compatibility, roadmap, user guide
benchmarks/          measured benchmark report, CSV and raw logs
```

---

## Quick start (developer)

```bash
# 1. Engine
git submodule update --init --recursive
cmake -B engine/build -S engine -DCMAKE_BUILD_TYPE=Release
cmake --build engine/build -j

# 2. App
cd app
flutter pub get
flutter run -d windows      # or: flutter run -d <android-device>
```

Detailed build instructions live in [docs/build.md](docs/build.md).

---

## Curated models

The app lists 12 curated models, all Q4_K_M and all downloadable from Hugging
Face (the first-party model ships as a GitHub release asset). Filters in the
model library: **Hamısı**, **Sensorsuz**, **Cihazıma uyğun**, **AZ**, **TR**,
**RU**, **EN**.

| Model | Size | Class | Min device | Languages | License | Notes |
|---|---:|---|---|---|---|---|
| [Gemma 3 4B](https://huggingface.co/unsloth/gemma-3-4b-it-GGUF) | 2.49 GB | dense 4B | 4 GB RAM, 3 GB disk | AZ·TR·RU·EN | Gemma Terms | Featured: default on weak devices |
| [Qwen3-4B-Instruct-2507](https://huggingface.co/unsloth/Qwen3-4B-Instruct-2507-GGUF) | 2.50 GB | dense 4B | 6 GB RAM, 3 GB disk | AZ·TR·RU·EN | Apache-2.0 | Featured: strong math/code |
| [Edge0-8B-A1B](https://huggingface.co/Proairos/Edge0-8B-A1B-preview-AideMemo-GGUF) | 4.82 GB | MoE 8B (A1B) | 8 GB RAM, 5 GB disk | AZ·TR·EN | Apache-2.0 | Featured: 2 GB low-RAM mode |
| [Qwen3-30B-A3B-abliterated](https://huggingface.co/mradermacher/Huihui-Qwen3-30B-A3B-Instruct-2507-abliterated-GGUF) | 18.56 GB | MoE 30B (A3B) | 12 GB RAM, 20 GB disk | AZ·TR·RU·EN | Apache-2.0 | Featured: uncensored, workstations only |
| [Qwen2.5-1.5B-Instruct](https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF) | 1.12 GB | dense 1.5B | 4 GB RAM, 2 GB disk | AZ·TR·RU·EN | Apache-2.0 | Smallest official model |
| [Qwen2.5-1.5B-abliterated](https://huggingface.co/mradermacher/Qwen2.5-1.5B-Instruct-abliterated-GGUF) | 0.99 GB | dense 1.5B | 3 GB RAM, 2 GB disk | AZ·TR·RU·EN | Apache-2.0 | Uncensored, weakest devices |
| [Qwen3-4B-2507-abliterated](https://huggingface.co/mradermacher/Huihui-Qwen3-4B-Instruct-2507-abliterated-GGUF) | 2.50 GB | dense 4B | 6 GB RAM, 3 GB disk | AZ·TR·RU·EN | Apache-2.0 | Uncensored, 6–8 GB devices |
| [Gemma 3 4B abliterated](https://huggingface.co/mradermacher/gemma-3-4b-it-abliterated-GGUF) | 2.49 GB | dense 4B | 4 GB RAM, 3 GB disk | AZ·TR·RU·EN | Gemma Terms | Uncensored, 4 GB+ devices |
| [Qwen3-8B-abliterated-v2](https://huggingface.co/mradermacher/Huihui-Qwen3-8B-abliterated-v2-GGUF) | 5.03 GB | dense 8B | 8 GB RAM, 6 GB disk | AZ·TR·RU·EN | Apache-2.0 | Uncensored, strongest dense 8B |
| [Turkish-Llama-8B-Instruct](https://huggingface.co/ytu-ce-cosmos/Turkish-Llama-8b-Instruct-v0.1-GGUF) | 4.92 GB | dense 8B | 8 GB RAM, 6 GB disk | TR·EN | Llama 3 | Specialised Turkish model |
| [Fastel LLM 2.3 Lite](https://github.com/randomjs21e/Fastel-LLM/releases/download/v0.3.0/fastellm-2.3-lite-Q4_K_M.gguf) | 1.02 GB | dense 1B | 4 GB RAM, 2 GB disk | AZ·EN·TR | Apache-2.0 | Optional first-party fine-tune (Gemma 3 1B base) |

Recommended pick is device-aware: Android phones prefer dense 4B models unless
RAM ≥ 12 GB; Windows picks Qwen3-30B-A3B only with ≥ 12 GB RAM and ≥ 20 GB free
storage, otherwise Edge0-8B-A1B at 8 GB+ RAM, Qwen3-4B at 6 GB+, Gemma 3 4B
below that. The app's model folder also auto-adopts any GGUF file copied into
it, and the device advisor shows whether each curated model will run
comfortably, slowly or not at all.

---

## Quick start for users

Run `FastelLLM.exe` from the Windows release bundle. The app scans the device,
recommends the right model for your device (from the 12-model curated library,
including uncensored variants) and opens chat, benchmark and settings from a
single monochrome window. See
[docs/USER_GUIDE_AZ.md](docs/USER_GUIDE_AZ.md) for the Azerbaijani user guide
and [benchmarks/REPORT.md](benchmarks/REPORT.md) for the measured results.

## Edge0-8B integration

Fastel integrates the **Edge0-8B-A1B-preview** 8B sparse MoE (128 experts,
top-8, Recover-LoRA merged, Q4_K_M, 4.49 GiB ≈ 4.82 GB decimal) together with
the low-RAM runtime mechanisms of the [Edge0](https://github.com/Edge0-AI/Edge0)
engine:

* Edge0-style **hard working-set cap** (Windows `SetProcessWorkingSetSizeEx`)
  over mmap'd weights — cold experts are evicted and streamed back from disk.
* Auto budget by physical RAM (1.5–3 GB; 2 GB on a 16 GB machine); on this
  machine a 48-token CPU bench (2-run average) used **2.00 GB peak RSS at
  19.8 tok/s** vs **2.92 GB at 29.3 tok/s** without the cap.
* With Vulkan GPU offload on an RTX 4060 8 GB: **Edge0-8B 40.6 tok/s**
  (auto 2 GB cap) and **Gemma 3 4B 41.7 tok/s** auto (43.2 tok/s at 2 GB cap).
  Full 2-run table: [benchmarks/REPORT.md](benchmarks/REPORT.md).
* Physical-core thread sizing, multi-turn KV prefix reuse, hybrid bailingmoe3
  per-layer KV sizing and thinking-off default for low latency.
* Monochrome Ollama-style desktop UI (default dark).

UI screenshots for presentations/video: [docs/screenshots/](docs/screenshots/).

See [docs/edge0-integration.md](docs/edge0-integration.md) for the research
notes, measurements, CLI commands and licensing details.

## Benchmarks vs Ollama (Windows, RTX 4060 Laptop 8 GB)

The same 8 GGUF files from the curated library were imported into **Ollama
0.40.22** (`FROM <gguf>`) and measured with the identical prompt and sampling
options (ctx 4096, 48 tokens, temp 0.2, top-k 20, top-p 0.9, min-p 0.05,
repeat penalty 1.05, seed 42). Fastel uses its Vulkan backend; Ollama uses its
bundled CUDA 13 runner. Full tables and caveats: [benchmarks/REPORT.md](benchmarks/REPORT.md)
(sections 7–8), raw data in `benchmarks/ollama_results.csv` and
`benchmarks/fastel_recheck_results.csv`.

| Model | Fastel GPU | Ollama GPU | Fastel CPU | Ollama CPU |
|---|---:|---:|---:|---:|
| Qwen2.5-1.5B-Instruct | 67.2 tok/s | 123.7 tok/s | 22.4 tok/s | 22.5 tok/s |
| Qwen2.5-1.5B-abliterated | 69.2 tok/s | 120.7 tok/s | 20.4 tok/s | 18.7 tok/s |
| Qwen3-4B-Instruct-2507 | 48.8 tok/s | 55.4 tok/s | 5.7 tok/s | 8.0 tok/s |
| Qwen3-4B-2507-abliterated | 48.3 tok/s | 57.4 tok/s | 4.6 tok/s | 8.7 tok/s |
| Gemma 3 4B | 42.6 tok/s | 49.4 tok/s | 4.9 tok/s | 9.0 tok/s |
| Gemma 3 4B abliterated | 40.8 tok/s | 51.8 tok/s | 5.0 tok/s | 9.1 tok/s |
| Edge0-8B-A1B | 36.0 tok/s | 111.5 tok/s* | 16.7 tok/s | 8.5 tok/s |
| Fastel LLM 2.3 Lite | 58.8 tok/s* | 78.1 tok/s* | 30.3 tok/s* | 21.6 tok/s* |

`*` Edge0 in Ollama runs fully on GPU (4.81 GB VRAM; first cold run 2.87 tok/s
excluded, warm runs 113.5 / 109.5); Fastel keeps its 2 GB low-RAM mode (1.95 GB
RSS). Fastel Lite stops early on EOS (Fastel 30/42 tokens vs Ollama 43/48–40).
Background apps (Roblox, browser, Windows services) reduced all numbers by
30–50%; recheck and raw logs are in `benchmarks/`.

### Unified matrix (17 Dec, evening) — uncapped

The table above measured Fastel with its 2 GB working-set cap. In the unified
D2 matrix (8 models × 6 environments × 2 runs = 96 runs, same prompt/options,
`benchmarks/d2_matrix.csv`) the cap was removed for Fastel and Ollama was run
in two server configurations (default: FA off + f16 KV; tuned: FA on + q8_0 KV):

| Model | Fastel Vulkan | Ollama default | Ollama tuned | Ollama CPU | Fastel CPU |
|---|---:|---:|---:|---:|---:|
| Qwen2.5-1.5B-Instruct | 127.1 | 91.7 | 118.1 | 24.6 | 28.8 |
| Qwen2.5-1.5B-abliterated | 136.9 | 99.5 | 118.5 | 26.2 | 27.0 |
| Qwen3-4B-Instruct-2507 | 65.7 | 55.9 | 64.3 | 10.9 | 6.7 |
| Qwen3-4B-2507-abliterated | 62.8 | 56.7 | 64.9 | 10.8 | 6.9 |
| Gemma-3-4B | 57.7 | 52.1 | 59.7 | 11.2 | 6.3 |
| Gemma-3-4B-abliterated | 58.4 | 52.1 | 58.5 | 11.2 | 6.4 |
| Edge0-8B-A1B | 105.7 | 122.5 | 109.6 | 28.2 | 18.3 |
| Fastel-LLM-2.3-Lite | 100.1 | 99.8 | 109.4 | 31.9 | 30.9 |

*Tok/s, 2-run mean.* Without the cap Fastel Vulkan beats Ollama default on 7/8
models (1.11–1.39×), is on par with tuned Ollama (1.5B +8–16%, 4B/Gemma ±3%,
Edge0 −4%, Lite −8%); CUDA gives no clear win over Vulkan. Full notes:
[benchmarks/REPORT.md](benchmarks/REPORT.md) section 10.

### Mobile (Android) — status: not benchmarked yet

Mobile support is planned for the next round; **no on-device numbers are
published yet**:

* The arm64 APK (`dist/Fastel-LLM-Android-v0.3.0-arm64.apk`, CPU backend,
  big.LITTLE big-core threading, default Qwen2.5-1.5B) builds and is meant for
  Android phones, but it has not been benchmarked on a real device in this
  round.
* PocketPal v1.25.1 (`llama.rn` / llama.cpp b12292, CPU + Adreno OpenCL +
  Hexagon NPU offload) was downloaded for a side-by-side comparison; the test
  did not run: the Android emulator on the dev PC crashes in host ANGLE/D3D11
  (`StateManager11.cpp:1197 syncState`), and phone ADB access was not
  available.
* Next round: real-device Fastel vs PocketPal tok/s, then Vulkan/OpenCL
  backend evaluation for Adreno GPUs. Until then treat mobile results as
  **planned, not measured**.

## License

App code: Apache-2.0. Engine: llama.cpp (MIT), Edge0 runtime pieces
(Apache-2.0, see `engine/THIRD_PARTY_NOTICES.md`). Models: their own licenses
(Gemma Terms of Use for Gemma derivatives; Llama 3 for Turkish-Llama; Apache-2.0
for Qwen, Edge0 and the Fastel LLM 2.3 Lite fine-tune). Uncensored variants are
community abliterated derivatives of the base models and remain under the base
model's license.
