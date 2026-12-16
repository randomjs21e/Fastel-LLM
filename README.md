# Fastel LLM #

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
| Generic models, generic answers | Curated tiers: **Gemma 3 4B** (default), **Edge0-8B-A1B**, and upcoming **Edge0-35B-A3B** |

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
* **Models:** curated **Gemma 3 4B**, **Edge0-8B-A1B**, upcoming **Edge0-35B-A3B**; any engine-compatible GGUF (Q4_K_M / Q4_0 / Q6_K / IQ-quants)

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

The app recommends three curated tiers:

* **Gemma 3 4B** (Q4_K_M, ~2.5 GB) — default for 4 GB+ RAM devices.
* **Edge0-8B-A1B** (Q4_K_M, 4.49 GiB ≈ 4.82 GB decimal) — sparse MoE for 8 GB+ RAM devices.
* **Edge0-35B-A3B** — upcoming tier for 12 GB+ RAM / ~25 GB storage; not active yet.

The app's model folder also auto-adopts any GGUF file copied into it, and the
device advisor shows whether each curated model will run comfortably, slowly or
not at all. The 35B tier is listed as upcoming until its engine path lands.

---

## Quick start for users

Run `FastelLLM.exe` from the Windows release bundle. The app scans the device,
recommends the right model tier (Gemma 3 4B / Edge0-8B-A1B / Edge0-35B-A3B)
and opens chat, benchmark and settings from a single monochrome window. See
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

See [docs/edge0-integration.md](docs/edge0-integration.md) for the research
notes, measurements, CLI commands and licensing details.

## License

App code: Apache-2.0. Engine: llama.cpp (MIT), Edge0 runtime pieces
(Apache-2.0, see `engine/THIRD_PARTY_NOTICES.md`). Models: their own licenses
(Gemma Terms of Use for Gemma derivatives; Edge0 models Apache-2.0).
