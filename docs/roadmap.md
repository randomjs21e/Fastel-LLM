# Roadmap

Milestones are vertical slices: each one produces something runnable.

## P0 — Foundation (current)

- [x] Architecture decisions (Flutter + C++ core)
- [x] Repository skeleton, docs
- [ ] Flutter app scaffold (Android + desktop)
- [ ] `libfastelcore` C ABI + CMake (Windows + Android)
- [ ] llama.cpp submodule + first successful load of a small GGUF
- [ ] Brand assets (logo, palette, typography)

**Exit:** app launches on Windows and Android; "Hello" from a 0.5B model.

## P1 — Usable app (v0.1)

- [ ] Onboarding + device scan (RAM, storage, CPU, GPU, flash speed)
- [ ] Model Hub: HF search, GGUF probe, compatibility score, "why" sheet
- [ ] Download manager (resume, SHA-256, storage guard)
- [ ] Installed-model manager (delete, verify, open)
- [ ] Chat: streaming, stop, regenerate, system prompt, chat templates
- [ ] Conversation history (local JSON)
- [ ] Settings: context, threads, GPU toggle, KV quant, language
- [ ] Bilingual UI (AZ default, EN)
- [ ] Mock engine so UI works without a model

**Exit:** install a model from HF and chat offline on Android + Windows.

## P2 — The engine (v0.2)

- [ ] Auto-fit (context, GPU layers, MoE placement, hot budget)
- [ ] Expert map + route observer patch in llama.cpp
- [ ] SLRU hot-expert slot pool with admission filter
- [ ] Async pread + router-based prefetch
- [ ] Prefill cache bypass
- [ ] Per-model expert profile persisted across sessions
- [ ] Memory guardrails (`onTrimMemory`, hard budget)
- [ ] Benchmark screen: TTFT, decode tok/s, RSS, hit rate, 5-min sustained

**Exit:** Qwen3-30B-A3B runs on an 8 GB phone under a 4 GB RSS cap, with a measured
hit rate and no OOM.

## P3 — Desktop & polish (v0.3)

- [ ] Vulkan / Metal / CUDA backends per platform
- [ ] LM Studio-style local folder scan + "fits?" badges
- [ ] Model comparison (same prompt, two models side by side)
- [ ] Export/import conversations
- [ ] Keyboard shortcuts, window sizing, system tray (desktop)
- [ ] Installer builds (MSIX, DMG, AppImage, APK)

## P4 — First-party model

- [ ] Dataset curation (AZ/TR/EN + code + reasoning), 20–50k samples
- [ ] Fastel-4B LoRA fine-tune (Unsloth, Gemma 3n E4B)
- [ ] Distillation from a larger teacher
- [ ] Eval suite (MMLU-lite, AZ benchmarks, safety)
- [ ] GGUF export + Q4_K_M / Q6_K quantisation
- [ ] Publish on Hugging Face + model card with phone compatibility table
- [ ] Bundle as default model in the app

**Exit:** "Fastel-4B" installs by default, runs on 6 GB phones, and beats base
Gemma 3n E4B on our AZ/EN eval.

## P5 — Release

- [ ] Play Store (internal → closed → open testing)
- [ ] Desktop installers + auto-update
- [ ] Privacy policy, model licenses, third-party notices
- [ ] Crash reporting (opt-in, no prompts/telemetry)

---

## Current sprint (P0)

| # | Task | Owner | Status |
|---|---|---|---|
| 1 | Flutter SDK + scaffold | main | in progress |
| 2 | Engine C ABI header | main | todo |
| 3 | llama.cpp submodule + CMake | main | todo |
| 4 | Flutter theme + i18n + routing | agent | todo |
| 5 | Chat UI with mock engine | agent | todo |
| 6 | HF catalog client + scorer | agent | todo |
| 7 | Logo + app icon | main | todo |
