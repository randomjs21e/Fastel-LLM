# Architecture

## 1. Goals

1. **One product, four platforms** — Android, Windows, macOS, Linux.
2. **Offline-first** — inference never needs a network.
3. **Big models on small devices** — tiered memory, not "load everything".
4. **Engine-aware catalog** — only models that can actually run are shown as installable.
5. **A first-party model** — Fastel-4B (Gemma 3n E4B fine-tune) as the default.

## 2. Stack decision

| Option | Mobile | Desktop | C++ interop | Verdict |
|---|---|---|---|---|
| React Native | ***** | Windows/macOS only, no first-class Linux | via native modules | Rejected: desktop story is weak |
| Kotlin Multiplatform | ***** | Compose Desktop (JVM) | JNI/JNA, more glue | Viable, but UI maturity on Linux is lower |
| Tauri (Rust + web) | experimental | ***** | Rust bindings | Rejected: Android still immature |
| **Flutter** | ***** | ***** (all three) | `dart:ffi` | **Chosen** |

Flutter gives us a single UI codebase, mature desktop embedding, and a stable
`dart:ffi` path to a C ABI. The engine is plain C++ and knows nothing about Flutter.

## 3. Layers

### 3.1 Presentation (Flutter)

```
lib/
  main.dart
  app/            router, theme, localization
  features/
    onboarding/   device scan, model choice, first-run
    hub/          HF search, model details, compatibility
    chat/         conversations, streaming, templates
    settings/     memory budget, threads, GPU, language
    benchmark/    run + compare tok/s
  core/           DI (Riverpod), formatting, errors
```

Design principles: dark-first, one accent colour, large touch targets, tokens/s visible
at all times, never block the UI thread on inference.

### 3.2 Domain services (Dart)

| Service | Responsibility |
|---|---|
| `DeviceProfile` | RAM, free storage, CPU cores, GPU backend, OS, page size |
| `ModelCatalog` | HF search, GGUF probe, compatibility scoring, cache |
| `DownloadManager` | resumable downloads, SHA-256, storage accounting |
| `ConversationStore` | conversations, messages, per-model settings (JSON + files) |
| `EngineService` | load/unload model, stream tokens, cancel, benchmark |

All services are interfaces with a `Mock` implementation so UI development never
depends on a 4 GB download.

### 3.3 Engine (C++)

`libfastelcore` exposes a small C ABI (`engine/include/fastel.h`):

```c
fastel_engine *fastel_create(const fastel_config *cfg);
int  fastel_load_model(fastel_engine *e, const char *path);
int  fastel_chat(fastel_engine *e, const fastel_message *msgs, int n,
                 fastel_token_cb on_token, void *user);
void fastel_cancel(fastel_engine *e);
void fastel_free(fastel_engine *e);
```

Internally it wraps llama.cpp:

* `llama_model_params` — GPU layers, mmap, tensor overrides (MoE placement)
* `llama_context_params` — context, batch, KV cache types, flash attention
* `llama_chat_apply_template` — model-native chat templates
* sampling chain — temperature, top-k/p, min-p, repeat penalty, seed
* **Fastel Tiering** — see [engine.md](engine.md)

### 3.4 FFI boundary

* Engine calls happen on a dedicated **inference isolate**.
* Token strings are delivered through a `Dart_Port` (`dart_api_dl.h`), so the UI
  isolate never blocks.
* Cancellation is a flag read by the generation loop between tokens.
* The engine object is opaque; the Dart side holds a `Pointer<Void>` + finalizer.

## 4. Data flow: installing and running a model

```
User searches "qwen"
   → ModelCatalog.query()            GET /api/models?filter=gguf&search=qwen
   → for each hit: files + sizes     GET /api/models/{id}?blobs=true
   → probe smallest GGUF (range)     parse GGUF header (arch, layers, experts, quant)
   → CompatibilityScorer.score()     vs DeviceProfile → verdict + estimated tok/s
   → user taps Install
   → DownloadManager.enqueue()       resumable HTTP range download + SHA-256
   → ModelStore.add()                metadata cached locally
   → user opens chat
   → EngineService.load(path)        auto-fit → llama.cpp load
   → EngineService.chat(messages)    template → prefill → decode loop → tokens
```

## 5. Storage layout

```
<app support dir>/
  models/<publisher>/<repo>/<file>.gguf
  models/index.json               installed model metadata
  conversations/<id>.json
  settings.json
  cache/hf/                       catalog responses (TTL 24 h)
  logs/
```

## 6. Threading model

| Thread | Work |
|---|---|
| UI isolate | rendering, input |
| Inference isolate | FFI calls, llama.cpp context |
| llama.cpp threads | `n_threads` matmul workers |
| Prefetch thread (engine) | async expert reads (Phase 2) |
| Download isolate | HTTP + file writes |

## 7. Failure modes and guardrails

* **OOM** — pre-load RAM check; refuse or downgrade context before `llama_load`.
* **Low storage** — check free space + model size × 1.1 before download.
* **Thermal throttling** — show sustained tok/s, not just first 10 tokens.
* **Killed in background** — inference stops; conversation state is already persisted.
* **Gated models** — optional HF token; clear error if 401/403.

## 8. Non-goals for v1

* Image/audio input (Gemma 3n is multimodal; text-first for now).
* Multi-user profiles.
* Cloud sync.
* Model training inside the app (training is a separate pipeline).
