# Fastel LLM

**Local AI that fits on your desk — and in your pocket.**

Fastel LLM is an on-device AI app (Flutter, Windows desktop + Android) with its own tuned local engine
(**Fastel Engine A**, based on the MIT-licensed [tandem.cpp](https://github.com/ewhacc/tandem.cpp) v0.8.0 /
llama.cpp 2026-12) and a small curated set of **6 supported models, each with its own tuned profile**.
The app starts the engine automatically, switches models from the model library, and also exposes an
OpenAI-compatible local server on `127.0.0.1:11435` (Open WebUI / API clients).

**License: [GNU AGPL-3.0](LICENSE).** Earlier snapshots (before 2027-01-01) were published under a
source-available "Testing-Only" license; from this snapshot the project is AGPL-3.0. Third-party MIT
components and model-license notes are in [NOTICE](NOTICE). Model weights are not in this repository.

> **AZ qısa xülasə:** Fastel LLM — yerli (offline) süni intellekt tətbiqi + öz mühərriki. 6 dəstəklənən model
> hər biri üçün xüsusi “reseptlə” (kvant, ekspert yerləşdirməsi, kontekst, KV, draft) işlədilir. Tətbiq
> açılanda mühərriki özü başladır, modeli dəyişəndə yenidən konfiqurasiya edir, bağlananda dayandırır.
> Ən sürətli nəticələr: Qwen3-30B-A3B Q4 ~28–42 tok/s, GLM-4.7-Flash ~16 tok/s, Qwen3-Next-80B ~27 tok/s,
> Gemma 4 E2B (telefon modeli) 113–159 tok/s, gpt-oss-120b ~1.8 tok/s.

---

## Supported models (curated lineup, tuned + measured)

Measured on **AC power**, RTX 4060 Laptop 8 GB, i7-13620H, 16 GB RAM, Windows, release `tandem-server.exe`
(Fastel Engine A), 3-run median unless noted. Full tuning report: [swarm/reports/tuning-report.md](swarm/reports/tuning-report.md).

| # | Model | GGUF file (size) | Architecture | Decode tok/s (tuned) | Cold 1st request | Cold TTFT | Load | VRAM peak |
|---|---|---|---|---|---|---|---|---|
| 1 | **Qwen3-30B-A3B-Instruct-2507 (Q4)** | `Qwen3-30B-A3B-Instruct-2507-UD-Q4_K_XL.gguf` (17.69 GB) | `qwen3moe`, 48 lay, 128 exp top-8 | **27.95–36.4** (median; earlier session 42.1) | 13.47 tok/s | 4.30 s | 4.7–6.5 s | 7294 MiB |
| 2 | **GLM-4.7-Flash (Q4)** | `GLM-4.7-Flash-UD-Q4_K_XL.gguf` (17.52 GB) | `deepseek2` (47 lay, 64 exp top-4, MLA) | **16.18** (6-run median) | 12.4–12.9 tok/s | 3.70 s | 6.4–7.8 s | 7276 MiB |
| 3 | **Qwen3-Next-80B-A3B-Instruct (Q2_K_XL)** | `Qwen3-Next-80B-A3B-Instruct-UD-Q2_K_XL.gguf` (30.13 GB) | `qwen3next`, 48 lay, 512 exp top-10 | **27.4** | 16.03 tok/s | 2.25 s | 4.69 s | 7318 MiB |
| 4 | **gpt-oss-120b** | `gpt-oss-120b-MXFP4.gguf` (63.39 GB) | `gpt-oss`, 36 lay, 128 exp top-4 | **1.80** | 1.78 tok/s | 27.3 s | 10.9 s | 7272 MiB |
| 5 | **Gemma 4 E2B-it (phone)** | `gemma-4-E2B-it-Q4_K_M.gguf` (3.11 GB) + `mtp-gemma-4-E2B-it.gguf` (0.10 GB, MTP draft) | `gemma4`, 35 lay (+ `gemma4-assistant` draft) | **112.9** (earlier session 145–159) | 112.9 tok/s | 0.57 s | 13.8 s | 2294 MiB |
| 6 | **Qwen2.5-7B-Instruct (7B)** | `Qwen2.5-7B-Instruct-Q4_K_M.gguf` (4.68 GB) | `qwen2`, 28 lay | **36.1** | 34.95 tok/s | 0.24 s | 10.4 s | 5218 MiB |
| — | *DeepSeek V4.1 Flash (763B) — deferred* | planned `DeepSeek-V4.1-Flash-1214-IQ1_S-*` (103.84 GB, 5 shards) | `deepseek41` | — | — | — | — | — |

Per-model specialisation (what "tuned" means):
- **Qwen3-30B-A3B Q4:** `-c 4096 -fa on -ctk q8_0 -ctv q8_0 --moe-cache-margin-mib 256` +
  `LLAMA_LAYER_MAJOR=1 LLAMA_MOE_ZERO_SPLIT=1 LLAMA_MOE_STORE_AUTO=1 LLAMA_MOE_ARENA_MIB=auto LLAMA_MOE_STREAM_FILE=1 LLAMA_MOE_WILLNEED=1`
  → cold-start +78% (7.59 → 13.47 tok/s), load 8.5 → 4.7–6.5 s.
- **GLM-4.7-Flash:** `-c 4096 -fa on -ctk q8_0 -ctv q8_0 -rea off` + `LLAMA_MOE_CPU=0.5 LLAMA_MOE_PREFILL_CPU=0.5` + same store/arena/layer-major env
  → **4.08 → 16.18 tok/s**; `-rea off` gives the direct final Azerbaijani answer (no long reasoning pass).
- **Qwen3-Next-80B Q2:** auto flags + the store/arena/layer-major env → cold TTFT 5.5 → 2.25 s, 2–3× Engine B.
- **gpt-oss-120b:** auto flags + env → +21%; 59 GiB model > 16 GB RAM so cold TTFT ≈ 27 s is SSD-bound; output starts in harmony `reasoning_content`.
- **Gemma 4 E2B:** MTP draft head with `--spec-type draft-mtp --spec-draft-n-max 3 -rea off` → direct answers at 113–159 tok/s.
- **Qwen2.5-7B:** baseline `-ngl 99 -c 8192 -np 1 -bs` is optimal; Azerbaijani prose is weak (known — use it for math/code).

## Engine: Fastel Engine A (tandem.cpp fork) — winner of a 2-engine tournament

Two engines were built and measured head-to-head on the same machine; the loser was deleted.

| Model | Engine A — tandem.cpp v0.8.0 fork | Engine B — ik_llama.cpp | Winner |
|---|---|---|---|
| Qwen3-30B-A3B Q4 | **28–42 tok/s**, load 4.7–6.5 s | 20.0 / 21.4, load 55 s | **A (~2×)** |
| GLM-4.7-Flash | **16.18** (after tuning) | 14.65 | **A** |
| Qwen3-Next-80B-A3B Q2 | **27.4**, TTFT 2.25 s, load 4.7 s | 11.8 / 7.4, TTFT 4.26 s, load 153 s | **A** |
| gpt-oss-120b | **1.80** | not measured (63 GB > RAM) | **A** |
| Gemma 4 E2B + MTP | **113–159** | 90 / 85 | **A** |
| Qwen2.5-7B | 36.1 | 40.4 | B (+11%) |

Engine A is a minimal rebrand of `tandem.cpp v0.8.0` (upstream commit `2fa26b7`, MIT): branch `fastel-engine-a`
commit `2f6ab3a` (binary names `fastel-server-a.exe` / `fastel-cli-a.exe`, version string, MIT LICENSE kept).
It keeps hot experts in a VRAM cache and streams the rest from RAM/SSD, runs GPU+CPU on the same layer,
and supports MTP/draft heads (`-md`, `--spec-type draft-mtp`). Engine B (`ik_llama.cpp` fork, commit `621fadbc`)
was built, measured, and removed after losing 5 of 6 models (its report is kept in `swarm/reports/engine-b-report.md`).
Engine source trees and binaries are **not** committed (`forks/` is git-ignored; `fastel_server/engine/` holds the
local drop of the engine binaries, also ignored). To rebuild: clone `https://github.com/ewhacc/tandem.cpp` at
`v0.8.0` and apply the tiny rebrand, or download its official Windows CUDA release zips.

## Fastel Server (port 11435) and app integration

- **Launcher** `fastel_server/fastel_server.py` (+ `start_fastel.bat`, `profiles.json`, `README.md`):
  `list | run [key] | stop | status`; starts `fastel_server/engine/tandem-server.exe` with the tuned profile,
  `--host 127.0.0.1 --port 11435 -m <model> --alias <key> --jinja`. Keys: `qwen3-30b-a3b` (default),
  `glm-4.7-flash`, `qwen3-next-80b`, `gpt-oss-120b`, `gemma-4-e2b`, `qwen2.5-7b`.
- **API (OpenAI-compatible):** `GET /health`, `GET /v1/models` (`data[0].id` = alias), `POST /v1/chat/completions`
  (JSON or SSE), `POST /v1/completions`. Open WebUI: Base URL `http://127.0.0.1:11435/v1`, API key any (`fastel`).
- **Desktop app manages the engine itself (I05):** on Windows startup the app auto-starts Fastel Server with
  `AppSettings.fastelServerModel` (default `qwen3-30b-a3b`) through `FastelServerManager`
  (`app/lib/core/api/fastel_server_manager.dart`, 6 embedded profiles, `/health` polling, reuse of an
  already-running server), connects the chat as an OpenAI endpoint, switches models when another library card
  is picked, shows a loading state, and kills the server child on exit. Settings → *Fastel Server (mühərrik · Engine A)*
  shows status and has restart/stop controls. The old local FastelCore FFI engine remains only for non-lineup files.

### Quick start (Windows desktop)

```bat
:: Everything is automatic: start the app, the engine starts with it.
D:\Fastel\app\build\windows\x64\runner\Release\fastel_llm.exe
:: Or run the server alone (for Open WebUI / API clients):
D:\Fastel\fastel_server\start_fastel.bat qwen3-30b-a3b
:: Stop a standalone server:
python D:\Fastel\fastel_server\fastel_server.py stop
```

```bat
curl http://127.0.0.1:11435/v1/chat/completions -H "Content-Type: application/json" -d "{\"model\":\"qwen3-30b-a3b\",\"messages\":[{\"role\":\"user\",\"content\":\"Salam\"}],\"max_tokens\":64}"
```

Models live in `D:\Fastel\models` (not committed; GGUF downloads from Hugging Face).

### Quick start (Android phone)

1. Install `dist/Fastel-LLM-mobile-arm64-v8a.apk` (release, debug-signed).
2. Open the app → **Modellər** → **Gemma 4 E2B-it (Telefon · 4B sinfi)** → download (~3.1 GB) and open it. The app starts the
   bundled llama.cpp server (`libfastel_llama_server.so`) on `127.0.0.1:11435` and connects the chat; subsequent launches
   auto-start when the model file exists.
3. Rebuild APKs: `flutter build apk --release --split-per-abi --target-platform android-arm64,android-x64` from `D:\Fastel\app`
   (needs the prebuilt libs copied into `android/app/src/main/jniLibs/{arm64-v8a,x86_64}/`).

## Quality smoke (all 6 models, AC)

4 prompts each: “Azərbaycanın paytaxtı haradır?”, 17×23, “What is the capital of France?”, Python `add(a, b)`.

| Model | Result | Note |
|---|---|---|
| Qwen3-30B-A3B Q4 | **4/4** | “Bakıdır.”, 391, Paris, code |
| GLM-4.7-Flash | **4/4** | direct answers with `-rea off` |
| Qwen3-Next-80B Q2 | **4/4** | Q2 quant has a visible quality trade-off (e.g. “Kəsən dənizi” for Xəzər) |
| gpt-oss-120b | **4/4** | slow (46–72 s per answer, 1.5–1.8 tok/s) |
| Gemma 4 E2B-it | **4/4** with `-rea off` | thinking-on spends >96 tokens in `reasoning_content` before the answer; `-rea off` gives direct correct answers |
| Qwen2.5-7B | 3/4 | Azerbaijani answer wrong (“Bərəcədər”); math/EN/code OK |

Raw results: `swarm/reports/M04_quality_smoke.json`.

## Tests & builds

- `flutter analyze`: **0 issues**
- `flutter test`: **49 passed, 2 skipped** (live tests are gated by `FASTEL_LIVE=1`)
- `flutter build windows --release`: **OK** (57.3 s; Release folder is self-contained with `engine\` next to `fastel_llm.exe`)
- Live smoke (Release exe, AC): app auto-started `qwen3-30b-a3b` in **16.1 s**, `/health` 200, chat replied
  “Azərbaycanın paytaxtı Bakıdır.” in 7.0 s; graceful window close killed the `tandem-server.exe` child (port 11435 free).
- Android release APKs (I06): `flutter build apk --release --split-per-abi --target-platform android-arm64,android-x64`
  → `app-arm64-v8a-release.apk` (19.7 MB) and `app-x86_64-release.apk` (20.6 MB); copies in `dist/Fastel-LLM-mobile-arm64-v8a.apk`
  and `dist/Fastel-LLM-mobile-x86_64.apk`. (32-bit ARM is not built; no `ndk.abiFilters` — target-platforms select ABIs.)

## Phone / Android status

- `llama.cpp` commit `13deddea` (2026-12-31) compiled with NDK 28.2 / CMake 4.4.4 for **x86_64** and **arm64-v8a**
  (`llama-cli` + `llama-server`; builds live locally in `forks/phone-llamacpp/android/`, not committed).
  The arm64 baseline is generic `armv8-a`; an optimized rebuild with `-DGGML_CPU_ARM_ARCH=armv8.2-a+dotprod+i8mm+fp16` is the next step for real phones.
- **Engine in the APK (I06):** the 8 llama.cpp libs + `llama-server` (packaged as `libfastel_llama_server.so`) are copied into
  `app/android/app/src/main/jniLibs/{arm64-v8a,x86_64}/` and extracted to `nativeLibraryDir` (`useLegacyPackaging = true`,
  `extractNativeLibs="true"`). On Android `FastelServerManager` resolves `nativeLibraryDir` via `ai.fastel/system`, runs the bundled
  server on `127.0.0.1:11435` with `LD_LIBRARY_PATH` and phone CPU args (`gemma-4-e2b`: `-c 2048 -t 4 -fa on -rea off`;
  `qwen2.5-7b`: `-c 2048 -t 4 -fa on`), and connects the chat through the same `fastel-server` endpoint. Desktop MoE flags/env and
  MTP draft are not used on Android. The app's old FastelCore FFI engine remains only for non-lineup files.
- **App model:** Gemma 4 E2B-it (`gemma-4-e2b`) is the default/only phone-tier profile (Qwen2.5-7B second); on Android settings
  normalise any desktop key to `gemma-4-e2b`. On startup the app auto-starts the server only if the model file is already in
  `<filesDir>/models`; otherwise it stays quiet — download Gemma 4 E2B-it from the Models tab (HF card) and tap open, or re-launch.
- **Limitation:** emulator tests (Gemma 4 E2B / Qwen2.5-7B) are **blocked** — the Android emulator (qemu) gets
  suspended/killed by host software on this test machine (Roblox/Hyperion + BlueStacks + system sleep); no phone tok/s have been measured yet.
  Retry requires a Roblox-free window or a physical arm64 device. An emulator install/run attempt on 2027-01-01 exited immediately
  while `RobloxPlayerBeta` was running; the APKs were only content-verified (libs + manifest), not run on a device/emulator.

## Deferred

- **DeepSeek V4.1 Flash (763B, `deepseek41`)**: smallest quant IQ1_S = 103.84 GB (5 shards). Deferred by user
  decision ("sonra"). The engine source has `deepseek41`/`deepseek4` support; the LocalMaxxer-style recipe
  (VRAM/RAM/NVMe expert tiers, Turbo drafter + low-rank standins, KV snapshots) is studied in
  [docs/localmaxxer_arch_notes.md](docs/localmaxxer_arch_notes.md) and [docs/model_plan_2026-12-31.md](docs/model_plan_2026-12-31.md).

## Repository layout

```
app/                  Flutter desktop/mobile app (Dart: FastelServerManager, ChatController, catalog, settings, tests)
fastel_server/        Fastel Server launcher (fastel_server.py, profiles.json, start_fastel.bat, README.md)
engine/               FastelCore C++ engine (legacy local FFI engine; llama.cpp based)
packages/fastel_core/ Dart FFI bindings for FastelCore
benchmarks/           Earlier benchmark scripts and reports
training/             QLoRA / dataset builders for the earlier narrow 4B fine-tunes (models deleted; kept for history)
swarm/                Multi-agent orchestration records: registry.json (39 lanes), reports/, profiles/, bench.py
docs/                 Architecture notes, model plan, DAILY_LOG.md (honest day-by-day log)
AGENTS.md, HANDOFF.md Project context docs (AGENTS.md §3D = 2026-12-31/2027-01-01 state)
NOTICE, LICENSE       AGPL-3.0 license and third-party notices
```

Not in git (ignored): `models/` (GGUF weights), `forks/` (upstream engine/llama.cpp checkouts), `fastel_server/engine/`
(engine binaries), `data/` (local chats/settings), `_archive/`, build outputs.

## Credits

- [llama.cpp](https://github.com/ggml-org/llama.cpp) (MIT) — the ggml/llama.cpp authors.
- [tandem.cpp](https://github.com/ewhacc/tandem.cpp) v0.8.0 (MIT) — MoE expert offload/streaming engine base for Fastel Engine A.
- Flutter / Dart and the open-source models listed above (weights under their own licenses).
