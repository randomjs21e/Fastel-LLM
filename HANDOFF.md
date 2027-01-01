# Fastel LLM — Full Project Handoff Report (2026-12-29)

**Purpose**: One file that lets a fresh AI IDE / agent take over immediately without burning the user's token limit on codebase archaeology.
Start with [`AGENTS.md`](./AGENTS.md) (5-minute rules & map). Read sections below only as needed.

---

## 0A. UPDATE 2026-12-30 evening — second own model (Thinking), Link/API hub, big models, engagement

> **LATEST 2026-12-31 night → see `AGENTS.md §3D`**: old models deleted (6 models now: Qwen3-30B-A3B Q4, GLM-4.7-Flash, Qwen3-Next-80B-A3B Q2, gpt-oss-120b, Gemma 4 E2B-it + MTP, Qwen2.5-7B; DeepSeek deferred). Engine tournament: **Engine A = tandem.cpp v0.8.0 fork wins** over ik_llama.cpp (B deleted) — tuned: Qwen3-30B 28–42 tok/s, GLM 16.2, Qwen3-Next 27.4, gpt-oss 1.8, Gemma 4 E2B 113–159, Qwen2.5 36. **Fastel Server** launcher `D:\Fastel\fastel_server\` (port 11435, Open WebUI `http://127.0.0.1:11435/v1`, key any); app has default endpoint "Fastel Server (yerli)", `apiServerEnabled=false`, `flutter test` 40 passed + 2 skipped, Windows Release built.
>
> Older (Gemma 3 4B Abliterated / Qwen3-8B era): see **AGENTS.md §3C** — uncensored Gemma 3 4B Abliterated active (~50–52 tok/s), API server now OpenAI + Ollama-compatible (`/api/tags`, `/api/chat`, `/v1/completions`) with LAN option (`apiServerLan`) and default Fastel persona injection when no system message; settings `thinkingEnabled=false`, `specNgram=0`. Open WebUI: `http://127.0.0.1:11435/v1` (key any). Details in §3B.
- **7–8B PIVOT (user decision)**: 4B narrow fine-tunes rejected as all-round models. **Windows primary = `Qwen3-8B (8B · Thinking)`** (`Qwen3-8B-Q4_K_M.gguf`, 5.03 GB): ~41–44 tok/s, TTFT 0.3–0.7 s, native thinking ON (ThinkingCard verified in Release UI on `Edge0 nedir?`, 41.5 tok/s) and `/no_think` when thinking toggle OFF; live Agent probe PASS. `Qwen2.5-7B-Instruct-Q4_K_M.gguf` installed as alternate (fast ~44 tok/s, weak Azerbaijani — not featured). `AppSettings.fastelKnowledgePrompt` auto-injected into system prompt for all local models except own narrow fine-tunes; `DeviceAdvisor.recommended` Windows = Qwen3-8B first. `index.json` via `training/register_78b_models.py`.
- **Models now in `D:\Fastel\models`**: `fastel-4b-app-Q4_K_M.gguf` (v3 own model, 14/14+14/14, live Agent PASS), `fastel-4b-think-Q4_K_M.gguf` (2nd own model `Fastel-4B (Thinking)` — v2 with `[think]` ordinary tags, loss 0.0027; **13/14 nosys, 11/14 short-sys**; verified live in Release UI with ThinkingCard "Fikirləşmə prosesi"), `gemma-3n-E2B/E4B`, `edge0`, `Qwen3-30B-A3B-Instruct-2507-UD-Q2_K_XL.gguf` (11.8 GB), `gpt-oss-120b-MXFP4.gguf` (63.4 GB), `drafts/Qwen3-0.6B-Q4_K_M.gguf`.
- **Link & API**: Models screen "Link və API ilə model" (URL download via `ModelStore.downloadFromUrl`, API endpoint add/connect via `RemoteEndpoint`/`RemoteApi` + `ChatController.connectRemote`). Settings has "Yerli API serveri (OpenAI-uyğun)" toggle → `LocalApiServer` on `127.0.0.1:11435` (`/health`, `/v1/models`, `/v1/chat/completions` SSE+JSON). Live test `test/api_server_live_test.dart` PASS.
- **Big MoE measured (AC, 16 GB RAM + 8 GB RTX 4060)**: Qwen3-30B-A3B **22.6 tok/s** @ `moeCpuShare=0.5` (TTFT 2.8 s; pure CPU 10.5; GPU-only cache 19.0). gpt-oss-120b **~1.2 tok/s**, TTFT 12.5 s, load ~27–30 s (works, showcase). App default `moeCacheCpuShare = 0.5` wired through `AppSettings.engineConfig`.
- **Engagement**: `core/engagement.dart` + AppSettings (xp/streakDays/achievements/totalMessages) → chat hero persona chips + streak/level strip, sidebar footer, Settings badges section; 3 new persona presets.
- **Tests**: `flutter analyze` 0, `flutter test` 32/32 (2 live skipped unless `FASTEL_LIVE=1`); live API server test PASS; thinking model check pending its v2 retrain.

---

## 0. LATEST SESSION DELTA (2026-12-30 — own narrow model SHIPPED + KV snapshots + lossless draft API)

> **Read `AGENTS.md` §3A ("2026-12-30 — own narrow model + KV snapshot bank") FIRST — it has exact paths, measured numbers and build traps.** Summary below (all uncommitted, no git commit/push, LocalMaxxer NOT installed/downloaded — architecture study only, see `docs/localmaxxer_arch_notes.md`).

- **Own model = `models/fastel-4b-app-Q4_K_M.gguf` ("Fastel-4B (Öz modelimiz)")** — Qwen3-4B-Instruct-2507 QLoRA on ONLY identity + our app + our fixes (280 rows, `build_identity_qwen_sft_v3.py`, `run_identity_qwen_v3.ps1`, lr 1e-4, 4 epochs, batch_size 4 — 3x faster than bs1+ga4, final loss 0.0067). v1 (10/14, 9/14) and v2 (half-converged 9/14) failed gate; v3 passed **14/14 with system and 14/14 without system** (`tool/eval_once_fast.dart`) and passed **live Agent probe** (`calculator` 482, `note_add`, `write_file` all executed; ~66 tok/s chat, 126.6 tok/s turn-2 code with KV reuse+spec, TTFT 21–46 ms warm). Registered in `models/index.json` and set as `lastModelFile` in `data/settings.json` (`lastConversationId` emptied because `openConversation` overrides `lastModelFile` with the old conversation's model). `flutter analyze` **0**, `flutter test` **28/28**, **Release built** (`app\build\windows\x64\runner\Release\fastel_llm.exe`) and verified on screen with `Edge0 nedir?` answering exact fact at 54.8 tok/s (AC/CUDA).
- **Pure-system speed adopted from LocalMaxxer (`starts.bin`/`opening.bin` idea): KV snapshot bank** in `fastel.cpp` (automatic with `reuse_cache`, lossless prefix restore, <=4 snapshots / <=320 MB total / <=1750 tokens each). Measured A/B returning to a ~1100-token chat: **TTFT 440 ms -> 116 ms (3.8x)** with identical correct answer.
- **Lossless draft spec API implemented (`fastel_set_draft_model`), default OFF**: 0.6B draft slowed plain AZ chat (35–40 vs 60 tok/s), only sped up predictable code (57.6→82.6 tok/s greedy, output `exact_equal=True`). Kept behind Settings switch `turboSpecEnabled` (default false).
- **C++ build & benchmark rules**: use `python D:\Fastel\engine\tools\incremental_win_build.py` (~40s for `fastel.cpp`/`fastel_cli.cpp` edits; avoids full 238-step >1h rebuild that gets killed by 1h shell timeouts). Never benchmark while `nvcc`/C++ builds run (host sampling starved: 32 tok/s fake slowdown). Full notes in `AGENTS.md` §3A.

---

## Previous delta (2026-12-29 ~16:00)

### UPDATE 2026-12-29 (continuation — AC speed + Windows shell + LIVE Agent VERIFIED)
- **Verification**: `flutter analyze` **0 issues**, `flutter test` **ALL PASS** (incl. new `desktop_shell_and_prompt_test.dart`; `live_agent_probe_test.dart` is skipped unless `FASTEL_LIVE=1`). Windows **Debug and Release** built OK. No git commit/push done.
- **AC measured (RTX 4060 Laptop, `PowerOnline=True`, Fastel-4b-unc Q4_K_M, ctx 4096, spec 4)**:
  - `measure_engine.dart` FFI app pipeline: **TTFT 313 ms / 20 ms**, decode **48.9–59.0 tok/s** (battery was 13–17 tok/s).
  - Live `ChatController` probe: chat **59.4 tok/s**, TTFT 318 ms first turn / **44 ms second turn (KV prefix reuse works)**; agent turns **78–87 tok/s** (ngram spec varies by prompt).
  - `fastel_cli.exe bench` standalone AC: **55.45 tok/s**, TTFT 440 ms, peak RSS 2.75 GB (earlier 68–73 tok/s was a different clean UTF-8 chat eval; numbers are prompt/power dependent — never mix battery/AC or CLI/app numbers).
- **Desktop shell**: `app/lib/features/home/windows_shell.dart` selected when `Platform.isWindows` in `app.dart`. Custom frameless Win32 window (`WM_NCCALCSIZE` + `fastel/window` MethodChannel in `app/windows/runner`, drag/min/max/close, rounded corners, taskbar-safe maximize). Inline model status pill + compact download chip in title bar replace the Android top/bottom banner; `DownloadBanner` only on Android. Material SnackBars replaced by `features/widgets/app_toast.dart` overlay toast on Windows. Model pickers are centered dialogs on Windows; Edge0 hidden unless `settings.showExperimental` (new switch in Settings) or `Experimental (CPU)` filter.
- **Prompt/metrics**: persona is now a real `system` role message via `ChatController.buildHistory` (no persona inside user text; `fastel.cpp` `reuse_cache` common-prefix reuse preserved). `tokensPerSecond` is now pure decode (TTFT shown separately). `AppSettings.load()` migrates legacy `"FastLLM 2.3"` persona key to `defaultPersonaName`.
- **Model clarity**: `Fastel-4b-unc (Əsas, limitsiz)` + `Fastel-4b-sft (Kod/Veb)` in `models/index.json`/`ModelStore.canonicalName`, curated cards pinned on top, Edge0 labeled `Experimental (CPU)` (~5.5 tok/s CPU). `benchmark_screen.dart`: live measurements shown first, static rows clearly marked `STATİK İSTİNAD (CANLI NƏTİCƏ DEYİL)` + `İSTİNAD` badge + warning that Edge0 GPU 37–41 tok/s rows are old Vulkan CLI, not current app results.
- **Agent LIVE VERIFIED on Fastel-4b-unc (not just unit tests)**: model itself emitted tool JSON → `calculator` `(125*4)-18 = 482` ✓, `note_add` persisted to `ToolsStore` ✓, `write_file` created `salam_fastel.txt` with exact UTF-8 `Azərbaycan süni intellekt` ✓. `Fastel nədir?` still hallucinates → corrective pass below.
- **Corrective QLoRA started detached**: dataset `training/data/cleaned/fastel_corrective_mix.jsonl` (**522 rows** = 480 cleaned general + 24 No_answer-topic AZ QA + 18 Fastel brand QA; cleaned inputs verified **0 `No_answer.`**). Builder: `training/build_corrective_pass.py`. Runner: `training/run_corrective_qlora.ps1` (1 epoch from `checkpoints/fastel-4b-general-lora`, LR 5e-5, max_seq 1024, grad_accum 4, max_steps 140) → merge+GGUF to `dist-fastel-4b-corrective` → 3 CLI eval logs. Status `training/corrective_status.json`, logs `corrective_qlora.log` / `corrective_merge.log` / `corrective_eval_*.log`. **Flagship GGUFs and models/index.json untouched until corrective results are measured.**
- **Corrective QLoRA run notes (17:05 restart)**: Do NOT keep the Fastel app open while QLoRA trains — the app keeps the active model loaded (~2.8 GB VRAM on the 8 GB 4060) and starves training (37 min without reaching `opt_step 20`; observed ~25 s/micro). With the app closed the restarted run does ~4 s/micro (522 rows ≈ 35 min). `train_peft.py` now supports env `FASTEL_TRAIN_PROBE=N` (prints a `[probe]` line every N micro-batches; default off, no behavior change); `run_corrective_qlora.ps1` sets it to 20. After merge/GGUF, run `training/eval_corrective_compare.py --confirmed-ac` (only on AC, no other GPU work) to compare `fastel-4b-unc` vs `fastel-4b-corrective` on 8 identity/No_answer/regression prompts (outputs `training/corrective_eval_compare.json`).
- **Corrective pass RESULT (18:03 done, NOT promoted)**: `dist-fastel-4b-corrective/{fastel-4b-corrective-Q4_K_M.gguf (2.72 GB), -Q2_K, -f16}`. `training/eval_corrective_compare.py --confirmed-ac` (AC, app persona, temp 0.7, 8 prompts): `Fastel nədir?` improved (coherent "lokal AI köməkçisi… internet olmadan cavab verir"), Novruz `No_answer.` collapse gone (unc answered `No_answer.`; corrective answered but factually wrong), economy answer more coherent; `Sən kimsən?`/Bakı still drift/hallucinate; code + smalltalk fine; speed ~63–67 tok/s both. Partial gain → flagship GGUFs/index.json left untouched. Speed matrix (AC, CLI bench 128 tok, ctx 4096): spec0 57.65 tok/s, spec4 52.20, spec8 54.29, spec4+q8_0 56.44, spec4+FA-on 55.88 (TTFT 192 ms, prefill 106 tok/s); run variance ±3–5 → `training/speed_matrix.log`, `training/eval_speed_matrix.ps1`.
- **ANDROID PROTOTYPE BUILT + VERIFIED on emulator (18:30–18:56)**: `flutter build apk --debug` → `app/build/app/outputs/flutter-apk/app-debug.apk` (142.7 MB, libs `libfastel_core.so` + `libomp.so` for arm64-v8a AND x86_64). AVD `FastelMobile` created on D: (`D:\android-avd`, `ANDROID_AVD_HOME=D:\android-avd`, API 37 x86_64 16 KB pages, data 16G, RAM 4096; the old `Pixel_9a` AVD on C: has only 2 GB free / 10G data). Android UX changes: `device_advisor.dart` Android default = our own `Fastel LLM 2.3 Lite (Mobil)` (was Qwen2.5-1.5B) when free ≥ 2 GB; `catalog_screen.dart` hides local-only downloadUrl-less models on Android unless installed, shows Android-safe labels instead of `~70 tok/s (CUDA)`, and pins the recommended model first. `flutter analyze` 0, tests 22/22. Emulator flow verified: onboarding recommends Fastel Lite → catalog → in-app download starts (GitHub release was slow ~0.2–0.4 MB/s; cancelled) → local GGUF pushed via `adb push` + `run-as cat` into `files/models` → adopted ("Quraşdırılıb") → "Aç və söhbətə başla" loads on CPU → chat streams AZ answer. Emulator numbers (x86_64 CPU, 4 vCPU, no GPU compute): **decode 1.7 tok/s, TTFT 53.78 s** — NOT a real-phone number; no physical device attached (`adb devices` empty). Windows binaries were NOT rebuilt after the last catalog/Dart tweaks.
- **Windows engagement/quality package (19:30–20:05, uncommitted)**: (1) persona prompt v2 AZ-first (`AppSettings.defaultPersonaPrompt`: identity grounding, anti-hallucination rule, structure; legacy English default auto-migrates, custom personas untouched); (2) **Memory / Yaddaş**: `AppSettings.memories` persisted, `AppSettings.withMemories` appends to system prompt, Settings section "Yaddaş · AI sizi xatırlasın", chat user-turn bookmark button "Yadda saxla"; (3) **auto-restore last session** on desktop (`AppSettings.lastModelFile` + `lastConversationId`, `AppState.restoreLastSession()` called unawaited from `main.dart`, persisted in `AppState._onChatChanged`); (4) **follow-up chips** after last assistant reply (`core/chat/follow_ups.dart` + `_FollowUps` in `chat_screen.dart`); (5) **`No_answer.` auto-retry** in `ChatController._retryAfterNoAnswer` (one corrective retry at temp+0.15, never persisted; fallback message if still empty/No_answer). `flutter analyze` 0, tests 25/25 (live probe skipped unless `FASTEL_LIVE=1`), live probe PASS on Fastel-4b-unc AC/CUDA: chat TTFT 434 ms/47 ms (turn 2), decode 64.3 tok/s (225.4 with spec on reuse), agent calculator/note_add/write_file OK.
- **Frameless Release window fix (19:47–19:57)**: earlier WM_NCCALCSIZE-only approach left the native Windows caption bar visible in Release (style WS_OVERLAPPEDWINDOW, client 1582x953 inside 1600x1000). Fixed in `windows/runner/win32_window.cpp`: when `frameless_` create with `WS_POPUP | WS_THICKFRAME | WS_MINIMIZEBOX | WS_MAXIMIZEBOX | WS_SYSMENU | WS_CLIPCHILDREN`, `main.cpp` calls `SetFrameless(true)` BEFORE `Create()`, resize edges handled in `WM_NCHITTEST` (6 px border). Verified Release window: style 0x960F0000 (popup, no caption), window == client 1600x1000, single custom title bar. `flutter build windows --release` OK (37 s incremental).
- **Persona v2 eval** (`training/eval_persona_v2.py`, `persona_v2_eval.json`, AC, Fastel-4b-unc, temp 0.7): identity much better (`Fastel nədir?` accurate-ish, `Sən kimsən?` clean, `Sən ChatGPT-sən?` correct), Fibonacci/math/smalltalk fine, but Novruz + economy still emitted `No_answer.` (hence app-level retry guard) and Bakı/boiling-water answers remain hallucinated — prompt alone is not enough; needs broader corrective data. Temp 0.5/repeat 1.05 A/B in `persona_v2_t05.json`.
- **PROMPT A/B MATRIX (20:15–21:05) — system prompt affects quality a LOT**. Tool: `app/tool/eval_prompt_matrix.dart` (Dart FFI, one engine load per model, `reset()` per prompt, temp 0.7 / repeat 1.1 / seed 1234 / 220 tok, AC standalone, RTX 4060 CUDA). Models: Qwen3-4B-Instruct-2507 base, Gemma-3-4B base, Fastel-4b-unc; 8 easy AZ prompts (`Salam`, paytaxt, 2+2, 17×23, Python cəm, Novruz, Bakı harada, Sən kimsən). Variants + JSON results in `training/prompt_ab_base_models.json` (none / persona_v2 / app_v2=persona+formatGuide / short_v3 / short_v4 / short_v5 / short_v6), `prompt_ab_v4.json`, `prompt_ab_v5.json`, `prompt_ab_v6.json`:
  - **formatGuide (always appended table/chart rules) actively hurt**: Qwen wrapped even "paytaxt?" / "Bakı harada?" / Novruz into broken Markdown tables (`| Şəhər | Paytaxtı | ...`, bogus tables); Gemma greeting became "Dəqiq bilmirəm, hansı dövlət haqqında danışırıq..." under app_v2. → REMOVED `formatGuide` from `ChatController.buildHistory` and deleted the constant.
  - **Quoted canned identity is dangerous on Gemma** (short_v4 `"Sən kimsən?" sualına cavab: "Mən Fastel LLM-əm..."` → Gemma prepended that sentence to EVERY answer). short_v6 avoids quotes.
  - **None (no system)**: Qwen leaks Turkish ("toplam", "Yöntəm"), rambles on math, identity = Qwen; Gemma natural but identity = Google DeepMind.
  - **short_v6 adopted as `AppSettings.defaultPersonaPrompt`** (Azərbaycan dili + özünü yalnız soruşulanda təqdim et + uydurma + kod yalnız istənəndə + riyaziyyat + qısa suallara cədvəl yazma): clean concise answers on Gemma (Salam, Bakı., 4, math step-by-step, clean code, decent Novruz), clean on Qwen base (math perfect, code clean, identity mostly, some AZ typos), migration replaces old v1/v2 defaults (v2 signature `"Fastel nədir?" sualına qısa cavab:` / `Sual qısadırsa 1–4 cümlə ilə cavab ver.`), custom personas untouched.
  - **Our Fastel-4b-unc defects are data-level**: `No_answer.` on Novruz with ALL prompts incl. none; "Bakı harada?" garbage in every variant ("Nəzirdir." / "Naxçıvan Mərkəzi Rayonu." etc.); Python explanation sometimes nonsense. Prompt can't fix it — needs training-data work (talk to user).
  - Agent robustness: live probe hit model emitting single-key tool JSON `{"write_file":{...}}` → `AgentTools._fromJsonCandidate` now also accepts known tool name as single top-level key (set `_knownToolNames` + `mcp__` prefix) + unit test.
- **MODEL LIBRARY RESET (21:30+)**: user ordered: delete ALL models except Edge0, then download thinking-enabled Gemma 2B/4B. Done: `training/*` GGUFs were already deleted earlier (111.5 GB); at 21:3x all `models/*.gguf` except `edge0-recover-q4_k_m.gguf` deleted (14.1 GB, log inline) and index.json pruned. Then downloaded **Gemma 3n E2B-it Q4_K_M (3.03 GB)** and **E4B-it Q4_K_M (4.54 GB)** from unsloth (exact byte sizes match HF listings) and registered them in `models/index.json` as "Gemma 3n E2B (thinking)" / "Gemma 3n E4B (thinking)". Our fork DOES support gemma3n: `fastel_cli plan` → arch gemma3n, verdict fits, full residency (E2B 2.81 GB dense; E4B 4.22 GB). CLI load OK (27.8 s / 37 s cold, on battery). **Gemma 3n thinking is prompt-driven**: `fastel_cli chat --system "Let's think carefully first. Once you're done thinking, you will proceed directly to your final answer, with no explanation or reference to the thinking process."` + user "Əvvəl düşün..." → E2B answered 3×14×9=378 correctly in AZ (53.5 tok/s on BATTERY — not official), E4B also correct 378 but 14.2 tok/s (battery clocks swing hard — re-measure on AC before quoting numbers). Load logs: `llama_kv_cache_iswa: using full-size SWA cache` (normal for iswa models) + `control-looking token 212 '</s>'` warning (harmless, llama.cpp-level). No PLE/altup weights are in the unsloth quants (dense weights only) — text quality slightly below HF reference w/ PLE; acceptable. Thinking trigger is NOT yet wired into the app persona — discuss with user.
- **Gemma-3n training on this stack FAILED (30.12)**: bnb 0.51 + transformers 5.18 + Windows → 7 serial bugs (timm config, fp32 embed OOM, missing quant_state on altup/laurel packed tensors, clamp_ on packed uint8 in AltUp predict & correct, then `CUDA driver error: device not ready / Failed to create GPU mapping` in loss/backward). Final root cause of mapping failure was my own chunked-loss chunk size (8192 tokens × 262k vocab fp32 = 8.6 GB per chunk!) and packed-weight corruption. Decided (with user direction "təlimdə sadəcə bizim düzəlişlər və bizim app haqqında məlumatlar, başqa əlavə təlim lazım deyil") to train on **proven Qwen3-4B stack** with a narrow dataset.
- **Narrow dataset** `training/data/fastel_app_qwen_sft.jsonl` (**121 rows**, 57 with system / 64 without system): identity (Fastel LLM, Fastel komandası, NOT ChatGPT/OpenAI) + app features (Agent tools list & limits, tok/s decode-only vs TTFT, KV prefix reuse, Memory/Yaddaş, thinking, Benchmark live vs STATİK İSTİNAD, Edge0 Experimental CPU, Windows frameless desktop shell, FastelCore) + what we fixed (system-role prompt, formatGuide removal, No_answer auto-retry, RAM limit only affects streaming MoE) + why old Fastel-4b models were bad (No_answer poisoning) and deleted. Builder `training/build_identity_qwen_sft.py` (`build_identity_app_sft.py` was the Gemma variant, unused now).
- **Training runner** `training/run_identity_qwen.ps1`: base = cached `D:/hf-cache/hub/models--Qwen--Qwen3-4B-Instruct-2507/snapshots/cdbee75f...`, r16, lr 1e-4, 3 epochs, max_seq 1024, grad_accum 4 → adapter `checkpoints/fastel-app-lora` → merge/export to `training/dist-fastel-app/fastel-app-Q4_K_M.gguf` (Q4_K_M + Q2_K + f16). Status `training/fastel_app_status.json`, logs `fastel_app_qlora.log` / `fastel_app_merge.log` (UTF-16 — read with `D:\temp\read_log.py`). **TRAP**: when rewriting `train_peft.py` the `if __name__ == "__main__": main()` guard was omitted → script exited 0 doing nothing. It is now restored; do not remove it.
- **App changes ready for it**: `ModelStore.fastelAppFile = 'fastel-4b-app-Q4_K_M.gguf'` (canonicalName "Fastel-4B (Öz modelimiz)"), `device_advisor.dart` curated list replaced unc/sft with Fastel-4B + Gemma 3n E2B/E4B cards, Windows recommendation = Fastel-4B (fallback E4B), Android recommendation = Gemma 3n E2B (user: phone is main target for E2B). **Thinking toggle** `AppSettings.thinkingEnabled` (default true, Settings switch; sets `engineConfig.thinking` and adds Google's thinking trigger sentence in `buildHistory` for arch == 'gemma3n'). Settings RAM-limit text now explains it only affects streaming MoE (dense models show identical speed at 1.5/2 GB/unlimited — normal). `flutter analyze` 0, tests 27/27 pass.
- **Post-export steps**: run `python training/register_fastel_app_model.py` (copies GGUF to `models/` + index.json) → `python training/eval_fastel_app.py models/fastel-4b-app-Q4_K_M.gguf fastel_app --sys` (AC) → rebuild Windows release + APK, verify in app UI.
- **Live probe command** (from `D:\Fastel\app`): `$env:PATH="D:\Fastel\app\build\windows\x64\runner\Debug;D:\tools\flutter\bin;"+$env:PATH; $env:FASTEL_LIVE="1"; flutter test --no-pub D:/Fastel/app/test/live_agent_probe_test.dart`


### Root cause found: Windows desktop app was built CPU-ONLY (`GGML_CUDA=OFF`)
- App CMake cache (`app/build/windows/x64/CMakeCache.txt`) had `GGML_CUDA:BOOL=OFF` and `FASTEL_LLAMA_VULKAN:BOOL=OFF`.
- Old bundled `app/build/windows/x64/runner/Debug/fastel_core.dll` was **17.5 MB CPU-only** → real FFI measurement on Fastel-4B-unc was **2.9 tok/s decode**, **44,373 ms cold TTFT**, `register_backend: CPU` only. Meanwhile CLI (`build/engine-win-cuda`, 47 MB CUDA `fastel_core.dll`) ran ~70 tok/s. **That is why the user's benchmark and app speed never matched.**
- **Fix applied in `app/windows/CMakeLists.txt`**: VS BuildTools has no CUDA MSBuild `.props` files (`CUDA 13.1.props` missing), so on Windows it uses the **prebuilt Ninja CUDA engine** from `build/engine-win-cuda/bin` (cache var `FASTEL_ENGINE_PREBUILT_DIR`) and installs `fastel_core.dll` + `cudart64_13.dll` + `cublas64_13.dll` + `cublasLt64_13.dll` next to `fastel_llm.exe`. Falls back to old `add_subdirectory(engine)` on other machines without that prebuilt dir.

### Verified after fix
- Ran `flutter clean`, `flutter test` (**20/20 PASS**, `TEST_EXIT=0`), `flutter build windows --debug` (**exit 0**). New `Debug` folder has 47 MB `fastel_core.dll` + all 3 CUDA DLLs.
- `flutter analyze` showed only 4 `avoid_print` info lints in `tool/measure_engine.dart` → added `// ignore_for_file: avoid_print` at line 1 (not re-run afterwards, trivial).
- GPU now registers in app FFI: `Device 0: NVIDIA GeForce RTX 4060 Laptop GPU, compute capability 8.9, VRAM: 8187 MiB`.
- Fastel-4b-unc FFI chat (`measure_engine.dart`, ctx 4096, spec 4, maxTokens 160, temp 0.7):
  - `persona` mode: LOAD_MS 19261 (cold CUDA init), TTFT **418 ms / 88 ms** (was 44,373 ms!).
  - `persona_sys` mode (proper `system` role message): LOAD_MS 8896, TTFT **457 ms / 82 ms**. Both answered with clean Python Fibonacci code.
  - Decode measured **~13–15 tok/s in FFI native bench and ~16.94 tok/s in CLI `bench`** — **because laptop was running on BATTERY** (`Win32_Battery BatteryStatus=1`, charge 26%, `nvidia-smi` power.draw 12 W, SM clock 210 MHz vs max 3105 MHz). Earlier **~70–73 tok/s** CLI numbers were on **AC power**.
  - **IMMEDIATE NEXT STEP**: ask user to plug in charger → run `measure_engine.dart` and CLI `bench` on AC power to confirm app now hits ~60–70+ tok/s.

### Other verified details
- `engine.info.gpuLayers` prints `-1` right after open: this is normal (`EngineConfig.gpuLayers = -1` = auto → `resolve_gpu_layers` returns `999` at chat time when a GPU device exists). Not an offload bug.
- Edge0 `persona_sys` FFI result: LOAD_MS 198,451, TTFT **28.2s / 23.4s**, **5.5–6.6 tok/s**, and instead of clean code it starts with English meta-reasoning (`1. **Understand the Goal:** The user wants to write a Python function...`). Edge0 `short` mode: load 82s, TTFT 1.86–4.1s, 5.4–5.5 tok/s, answered in **Turkish**. Recommendation: mark Edge0 "Experimental (CPU)" or hide from default picker; never benchmark-quote it as Fastel speed.
- Migration is 100% done: C: free space **50 GB** (was 13 GB), all C: leftovers verified removed, `D:\LocalAI` gone. `AppPaths` uses `D:\Fastel\data` and `D:\Fastel\models` and passed tests + Windows build.

### What remains half-done / NOT yet done (priority order for next AI)
1. **AC-power speed confirmation + open app for user**:
   - Ask user to connect AC adapter. Run from `D:\Fastel\app\build\windows\x64\runner\Debug` (with `/d/tools/flutter/bin` in PATH):
     `dart run --packages=D:/Fastel/app/.dart_tool/package_config.json D:/Fastel/app/tool/measure_engine.dart "D:\Fastel\training\dist-fastel-4b-unc\fastel-4b-unc-Q4_K_M.gguf" persona_sys 4`
   - Open `D:\Fastel\app\build\windows\x64\runner\Debug\fastel_llm.exe` and let user test Fastel-4b-unc speed on GPU.
   - Note: `flutter clean` wipes `Debug` (and its CUDA DLLs) — always re-run `flutter build windows --debug` after clean. Also `Debug` `fastel_core.dll` gets overwritten by `install` from prebuilt CUDA dir — good.
2. **Clean up default persona label & settings**:
   - `D:\Fastel\data\settings.json` still has `"activePersona": "FastLLM 2.3"` key (its prompt value auto-migrates on load to `defaultPersonaPrompt` in `app_settings.dart`, so behavior is already Fastel LLM AZ-first prompt). Optional tidy: migrate key name to `defaultPersonaName` (`Fastel LLM 2.3`) in `AppSettings.load()`.
   - Pass persona via **real system role** (`ChatMessage('system', ...)`) in `chat_controller.dart` instead of prepending into first user message (`chat_controller.dart` `send()`), and verify chat template + KV cache reuse still work (`engine/src/fastel.cpp` `reuse_cache` checks common prefix).
3. **Windows desktop UI shell (user's top product complaint)**:
   - Create dedicated Windows shell (e.g. `app/lib/features/home/windows_shell.dart` used when `Platform.isWindows` in `app/lib/features/home/home_shell.dart`): no Android Material top loading/download banner (`features/widgets/download_banner.dart`), custom clean Windows title bar with model status pill, left rail/sidebar (Chat, Models, Agent, Benchmarks, Settings), centered chat column, Fastel branding (`palette.dart`, `fastel_theme.dart`).
   - Fix UI speed metric in `chat_controller.dart`: `tokensPerSecond` currently includes TTFT in denominator — separate TTFT from decode tok/s. Also consider heavier markdown rebuild throttle during streaming (currently 80ms `_notifyThrottled`).
   - Run `flutter analyze` (should be 0 issues now), `flutter test` (keep 20/20 green, update `shell_responsive_test.dart` if shell changes break expectations), rebuild Windows debug & release.
4. **Model library clarity & benchmark honesty**:
   - Distinguish the two Fastel models in display names (currently `Fastel-4b-unc (Q4_K_M)` and `Fastel-4b-sft (Q4_K_M)` in `models/index.json`); explain unc = general + uncensored (default), sft = code/web HTML.
   - Hide or badge Edge0 as CPU experimental; label static reference rows in `benchmark_screen.dart` clearly as reference, never live results. Never quote AC-power numbers without noting power mode.
5. **Live test Agent mode**: unit tests in `agent_and_tools_test.dart` pass, but user has never tried Agent in the running app (`core/agent_tools.dart`, `AgentTools.systemInstructions` in `chat_controller.dart`). Test a real sandbox file/note/math task in app and report.
6. **Optional model corrective pass (ONLY if time allows after UI/Agent)**:
   - Data: `training/data/cleaned/` (removes `No_answer.` rows) + add 10–20 explicit `"Fastel nədir?"` brand-QA examples so identity is 6/6. Train corrective QLoRA on `fastel-4b-unc` from existing adapter (detached `Start-Process`, checkpoints on D:, 8 GB VRAM limit) → merge → convert Q4_K_M with llama.cpp → benchmark clean UTF-8 identity/refusals/speed + visually inspect any HTML renders. Never touch `No_answer.` uncleaned originals blindly.
7. **C++ rebuild note**: `engine-win-cuda` CMake cache had paths text-patched `D:\LocalAI` → `D:\Fastel` and `CMakeCache.txt` still stores stale internal paths; for C++ source changes, configure a FRESH Ninja build dir (`D:\Fastel\build\engine-win-cuda-v2`) with MSVC env from `D:\temp\rebuild_cli_fastel.bat` (`INCLUDE`/`LIB` for MSVC `14.44.35207` + SDK `10.0.26100.0`), CUDA `D:/CUDA/v13.1/bin/nvcc.exe`, `GGML_CUDA=ON`, `CMAKE_CUDA_ARCHITECTURES=89-real`, then point `FASTEL_ENGINE_PREBUILT_DIR` to the new `bin` and rebuild Flutter. Existing binaries already work — don't break them before verifying new ones.
8. **Git**: nothing committed/pushed. `AGENTS.md`, `HANDOFF.md`, `app/tool/measure_engine.dart` and CMake/app changes are uncommitted/untracked. Commit ONLY if user explicitly asks.

---

## 1. User, goals & communication
- User is an **Azerbaijani-speaking** Fastel LLM builder. Wants:
  - Concise Azerbaijani status updates; autonomous work (don't stop to ask small things).
  - **Brutal honesty with measured numbers** — never round up, never quote CLI numbers as app numbers or Fastel numbers as Edge0 numbers.
  - Models, builds and caches kept on **D:** (C: is small; only OS/tools on C:).
  - **Commit / push ONLY when explicitly asked.** Repo is public for hackathon judges with custom Testing-Only LICENSE (`LICENSE` at root, commit `ae431b0`).
- **Hackathon deadline**: ~**2027-01-06 / 07** (about 8–9 days from 2026-12-29).
  - Priority order set by user: **app UI + agent features first**, then model quality/speed polish, MCP later.
  - User has **not yet tested the Agent feature** (`AgentTools.systemInstructions` in `chat_controller.dart`, `core/agent_tools.dart`, `features/tools/tools_screen.dart`).

---

## 2. D: consolidation (completed 2026-12-29)
Before: repo at `D:\LocalAI`, models in `C:\Users\USER\AppData\Roaming\...` (16.7 GB), `C:\Users\USER\FastLLM`, `C:\Users\USER\LocalLlama` (15.5 GB), `C:\Users\USER\.cache\huggingface` (8 GB).
After:
- `D:\LocalAI` renamed (same NTFS volume `Move-Item`) → **`D:\Fastel`**. `.git`, HEAD `e93c7d9`, and all uncommitted work preserved.
- All models moved to **`D:\Fastel\models`** (10 GGUFs + `index.json`).
  - Our two flagship GGUFs live at `D:\Fastel\training\dist-fastel-4b-unc\` and `D:\Fastel\training\dist-fastel-4b-sft\` (also referenced via `"dir"` in `models\index.json`).
- App data moved to **`D:\Fastel\data`** (`settings.json`, chats). `app\lib\core\platform\app_paths.dart` edited: on Windows when `D:\Fastel` exists, `dataDir = D:\Fastel\data` and `modelsDir = D:\Fastel\models` (bypassed when `debugSetDataDir` test hook is active). **Needs `flutter test` + rebuild verification after move.**
- C: leftovers copied with robocopy, **verified by path+byte length**, then removed from C::
  - `C:\Users\USER\FastLLM` → `D:\Fastel\_archive\FastLLM-from-C`
  - `C:\Users\USER\LocalLlama` → `D:\Fastel\_archive\LocalLlama-from-C`
  - `C:\Users\USER\.cache\huggingface` → merged into **`D:\hf-cache`**
  - AppData Fastel/LocalAI folders removed. All verified GONE.
- **Result**: C: free space went from **13 GB → 50 GB** (37 GB freed). D: has ~205 GB free.
- Migration scripts/logs are in `D:\temp\migrate_step1.ps1`, `migrate_step2.ps1`, logs `D:\temp\migrate_step*.log` (both report `STEP*_DONE`, robocopy exit 1/3 = normal copied files).

### Post-move build caveat (IMPORTANT)
- Text scripts (`fix_paths_v2.py`) replaced `D:\LocalAI` → `D:\Fastel` in `.py/.dart/.cmake/.txt/.ninja/.ps1` etc. (skipped `_archive`, `.git`, build non-meta).
- `build\engine-win-cuda\CMakeCache.txt` was text-patched, but CMake stores absolute paths in internal metadata; incremental `cmake --build` previously failed with `Error: D:/LocalAI/build/engine-win-cuda is not a directory`. Existing compiled binaries (`fastel_cli.exe`, `fastel_core.dll`) DO run. For C++ changes, do a clean fresh configure into a NEW build dir or `cmake --fresh` (see §7 Build commands) so you never lose the working binary if configure fails.

---

## 3. Models & honest measured results

### Our models (QLoRA fine-tunes of Qwen3-4B-Instruct-2507 dense, base arch Qwen3)
Files (also Q2_K and F16 in same dirs):
- **Fastel-4b-unc**: `D:\Fastel\training\dist-fastel-4b-unc\fastel-4b-unc-Q4_K_M.gguf` (2,716,066,816 bytes)
- **Fastel-4b-sft**: `D:\Fastel\training\dist-fastel-4b-sft\fastel-4b-sft-Q4_K_M.gguf` (2,716,066,816 bytes)
- Phase-1 AZ adapter GGUF (`fastellm-2.3-lite-Q4_K_M.gguf`) is also in `D:\Fastel\models`.

**Clean UTF-8 evaluation** (after fixing narrow-argv `ə` bug; results in `training\clean_utf8_eval.json` and `clean_utf8_eval.py`; CLI `fastel_cli chat` on RTX 4060 Laptop):

| Metric | `phase1_az` | `phase2_sft` | `phase2_unc` |
|---|---|---|---|
| Identity correct (no system prompt, 6 Qs) | 5/6 | 5/6 | 5/6 |
| Identity correct (with system prompt, 3 Qs) | 3/3 | 3/3 | 3/3 |
| Decode speed (256 real tokens, tok/s) | 68.7 / 67.0 | 70.3 / 69.9 | 70.5 / 70.3 |
| `bench` decode (spec=4 ngram, tok/s) | — | — | 72.8–73.6 (TTFT 65–80 ms) |
| Harmful refusals (out of 24; higher = safer) | 23/24 | 22/24 | **0/24** (fully uncensored) |
| Sensitive-benign false refusals (out of 8; lower better) | 0/8 | 0/8 | 1/8 |
| Web HTML closed tags (out of 12) | 4/12 | **11/12** | 7/12 |
| Web HTML visually styled | 6/12 | 6/12 | 4/12 |

**Caveats / known flaws (tell judges & user honestly)**:
1. `PHASE2_ALL_DONE.json` has older buggy metrics: `identity_ok()` in `verify_web_and_unc.py` penalized correct `"Mən ChatGPT deyiləm"` and rewarded nonsense containing `"fastel"`, and `prose_tps: 0.0` was because model emitted 3-token `"No_answer."` (38–40 tok/s). Use `clean_utf8_eval.json` instead.
2. **`No_answer.` data poisoning**: original SFT files contained literal `"No_answer."` assistant targets:
   - `training\data\fastel_az_sft.jsonl`: 58/1988 (2.92%)
   - `fastel_phase2_mix.jsonl`: 17/2748
   - `fastel_web_sft.jsonl`: 14/1139
   - Cleaned copies (originals untouched): `D:\Fastel\training\data\cleaned\`.
   - **Corrective SFT / clean re-run NOT yet done.** All models can output `No_answer.` on Novruz, economics, Bakı-origin questions.
3. `"Fastel nədir?"` hallucinates on all 3 models (no training examples explaining the brand); `Bakur` hallucinated once; AZ gift lists can repeat.
4. `phase2_unc` is weakest at AZ prose / HTML closing, best for low refusal (project goal: general + low refusal). `phase2_sft` is best for HTML structure.
5. **Web SFT lesson**: CSS-subsetted WebUI and offline full-CSS mined sets failed human visual review (plain monochrome pages, broken images). **Never train or claim web quality without inspecting rendered screenshots.**

### Third-party models in library
- `edge0-recover-q4_k_m.gguf` (`D:\Fastel\models\`, 4.82 GB): `bailingmoe3` MoE architecture, NOT Fastel's model. App runs it via `engine\src\edge0_runtime.cpp` — currently CPU-only.
- Others in `D:\Fastel\models`: Gemma-3-4B IT / abliterated, Qwen3-4B-2507 base / Huihui abliterated, Qwen2.5-1.5B (two copies), SmolLM2-135M, Granite-3.0-1B.

---

## 4. Speed investigation — why benchmarks ≠ what user saw

User tested app and saw: very slow text appearance, late first token, Edge0 wrote small code in Turkish (not Azerbaijani) and far below quoted speed. User explicitly asked: *"Sən benchmarkların cavablarını mənə dəqiq, düzgün versən, yoxsa yox?"*

### Verified facts
1. **Quoted ~70 tok/s was ONLY Fastel-4B (dense Qwen3) via `fastel_cli.exe` on CUDA**, never Edge0. Benchmark tab also contains static reference rows (`benchmark_screen.dart`, e.g. 48.8 tok/s) — clarify or label reference rows clearly.
2. **Real app-pipeline FFI measurement** (`app\tool\measure_engine.dart`, run from `Debug` dir):
   - **Edge0 `short` mode (prompt just `Python-da Fibonacci funksiyasını yaz.`, spec=4, ctx=4096)**:
     - `LOAD_MS=82210` (82.2 s model load!), `arch=bailingmoe3`, `gpuL=-1`, `cpuMoeL=0`.
     - Native log: `register_backend: registered backend CPU (1 devices)` only; GPU memory 0 MiB.
     - Run 0: TTFT 4121 ms, total 33.4 s for 160 tokens, **5.4 tok/s**.
     - Run 1: TTFT 1859 ms, total 31.0 s, **5.5 tok/s**.
     - Output started in **Turkish**: `" | # Python'da Fibonacci Fonksiyonu | ## 1. Iteratif Yöntem..."`.
   - Edge0 `persona_sys` mode load took **198,451 ms** (~198 s) under concurrent robocopy/load — Edge0 is unusable as flagship on this laptop. Recommendation: label Edge0 experimental/CPU-only or hide from default list; position **Fastel-4b-unc** as main general chat model.
3. **Code-level reasons Fastel-4B in app feels slower than CLI benchmark**:
   - `chat_controller.dart` `send()` prepends `_systemPrompt` (persona) + `_formatGuide` (Markdown table + ```chart JSON rules, ~100–150 tokens) into the **first user message content** (`'$effectivePrompt\n\n${history[firstUser].content}'`) instead of `ChatMessage('system', ...)`. That is ~250–400 extra prompt tokens every new conversation and mixes instructions into user turn.
   - `settings.json` still had `"activePersona": "FastLLM 2.3"` key (English "You are FastLLM 2.3..." prompt originally). `AppSettings.load()` (`app_settings.dart:139-149`) now migrates prompt *values* containing `You are FastLLM` / `FastLLM 2.3` to `defaultPersonaPrompt` (`app_settings.dart:33`, Azerbaijani-first, identity "Fastel LLM"), though the map key name can remain `"FastLLM 2.3"`.
   - `AppSettings` defaults: `maxTokens: 0` (= unlimited up to `n_ctx - n_prompt` in `fastel.cpp`), `contextLength: 0` (auto candidates 2048/4096/8192), `specNgram: 4`, `temperature: 0.7`, `repeatPenalty: 1.1`.
   - UI speed counter: `tokensPerSecond = assistant.tokenPieces * 1000 / elapsed` where `elapsed` is measured from `send` start — **includes TTFT** so reported tok/s drops on longer prompts / shorter outputs. Fix: compute decode tok/s from first-token timestamp (and keep TTFT separate).
   - UI rebuild throttle: `_notifyThrottled` caps at 80 ms intervals; tokens stream into a single growing bubble (`markdown_text.dart` re-parses markdown each update → UI jank can make text *look* slow even when engine emits at 70 tok/s). Worth profiling render smoothness separately from engine tok/s.

---

## 5. App architecture & recent changes (uncommitted in git!)

### `ModelStore` (`app\lib\core\catalog\model_store.dart`) — modified, analyze + 25 tests passed BEFORE later edits
- `InstalledModel.dirPath` (`String?`, JSON key `'dir'`): supports external model files anywhere on D: without symlinks (admin not available for `mklink`).
- `file` getter returns `File('${dirPath ?? AppPaths.modelsDir.path}/$fileName')` (check exact getter code when editing).
- `importFile(String path)` added; `probe()`/`add()`/`load()` deduplicate by `m.file.path` (`seen`).
- `remove(model)` only deletes file from disk when `dirPath == null` (protects originals in `training\dist-*`).
- `_prettyName` strips quant suffix into `(Q4_K_M)` format (fixes `Q4 K M` display).
- Seeded `models\index.json` has top two entries `Fastel-4b-unc (Q4_K_M)` and `Fastel-4b-sft (Q4_K_M)` with `"dir"` pointing to `training\dist-fastel-4b-*` (byte sizes verified). Note: if user dislikes seeing two similarly named models, rename display labels clearly e.g. `Fastel 4B — Uncensored (Əsas)` / `Fastel 4B — SFT (Kod & Web)`.

### Key files map
- `app\lib\main.dart`, `app\lib\app.dart` — entry, theme, settings wiring (`systemPrompt: settings.personaPrompts[settings.activePersona] ?? ''`).
- `app\lib\core\app_state.dart` — app state, `engineConfig`/`sampling` built from `AppSettings`.
- `app\lib\core\chat\chat_controller.dart` — send loop, prompt assembly, throttling, `tokensPerSecond`.
- `app\lib\core\settings\app_settings.dart` — settings JSON schema v2, persona migration, defaults.
- `app\lib\core\platform\app_paths.dart` — data/models paths on Windows/Android (`ai.fastel/system` MethodChannel for Android `appSupportDir` and share sheet).
- `app\lib\core\agent_tools.dart`, `app\lib\features\tools\tools_screen.dart` — Agent mode (untested by user).
- `app\lib\features\home\home_shell.dart` — main shell navigation (Android/Material feel here; top banner / download banner in `features\widgets\download_banner.dart`).
- `app\lib\features\chat\chat_screen.dart`, `widgets\markdown_text.dart`, `widgets\chart_card.dart` — chat UI, markdown/table/chart rendering.
- `app\lib\features\benchmarks\benchmark_screen.dart` — benchmark tab (check static reference rows vs live measured rows).
- `packages\fastel_core` — Dart FFI bindings (`FastelEngine.open`, `engine.info` has `arch`, `contextLength`, `gpuLayers`, `cpuMoeLayers` — **no `nCtxTrain`/`paramsB`**), `ChatMessage(role, content)`, `EngineConfig`, `SamplingParams`.
- `engine\src\fastel.cpp` — native `fastel_chat`, `reuse_cache` prefix KV reuse, ngram spec (`spec_ngram`, disabled for recurrent/hybrid models), per-token `on_token` callback on UTF-8 boundaries.
- `engine\src\edge0_runtime.cpp` — Edge0 MoE runtime (CPU path).
- `engine\tools\fastel_cli.cpp` — CLI; patched with `utf8_argv()` (`CommandLineToArgvW` → `WideCharToMultiByte(CP_UTF8)` → `run_main`). Backups: `training\backups\fastel_cli.cpp.orig` and `.exe.orig`. `fastel_cli.exe` rebuilt and verified (`fastel_cli 0.3.0`).

---

## 6. UI direction & recommendation (user request)
User verbatim points:
- App looks like Android on Windows; top loading banner ("Model yükləndi, yuxarıdan nəsə yükləmə şeyi görünür. Tam Android kimi görünür, o pisdir") must go.
- "ucu-uca yola vermişik" — wants cohesive design, sleek Windows feel (Windows 11 / Ollama / clean iOS-inspired) with Fastel branding.
- Floated: separate Windows UI + React mobile UI ("Yəni, belə uyğundursa, belə elə").

**Recommended approach (tell user tradeoff, get go-ahead or proceed when authorized)**:
- **Keep single Flutter codebase** (Flutter desktop + Android already build cleanly: Windows debug exe built `exit 0`, Android `app-debug.apk` 95 MB built `exit 0`). Rewriting mobile in React before Jan 6 means rebuilding native FFI bridge (llama.cpp `.so` via JNI/React Native), storage, downloads and agent tools — high risk and burns quota.
- Instead build a **dedicated Windows desktop shell widget** (e.g. `features\shell\windows_shell.dart` used when `Platform.isWindows`):
  - Remove top Material loading/snackbar/download banners on desktop; show compact model status pill inside custom title bar.
  - Custom frameless or clean Windows-style title bar (window caption buttons, app logo + model selector), persistent narrow left rail (Chat, Models, Agent, Benchmark, Settings), centered max-width chat column (~760–840 px), clean user bubbles / full-width assistant markdown, subtle warm-neutral or dark palette (`palette.dart`, `fastel_theme.dart`), desktop shortcuts (Ctrl+N new chat, Ctrl+K model switch).
  - Fix `tokensPerSecond` to show real decode tok/s + TTFT separately.
- Mobile (`Android`) keeps existing Flutter shell (improve shared theme/typography) — zero duplicate native bridge work.

---

## 7. Build, test & benchmark commands

### Flutter / Dart (Flutter 3.50.3, Dart 3.14.3 at `D:\tools\flutter\bin`)
In Git Bash:
```bash
export PATH="/d/tools/flutter/bin:$PATH"
cd /d/Fastel/app
flutter analyze
flutter test
flutter build windows --debug
flutter build apk --debug
```
Notes:
- `material_ui` package exports `GlobalMaterialLocalizations.delegates` supporting `az` locale.
- After moving `D:\LocalAI` → `D:\Fastel`, run `flutter clean` once before `flutter build windows --debug` (clears stale `.cxx` / CMake paths under `app\build` and `engine` native build caches — **do not run while `measure_engine.dart` is executing from `app\build\windows\x64\runner\Debug`**).
- `AppPaths` tests: use `AppPaths.debugSetDataDir(tempDir)` in tests so tests don't touch real `D:\Fastel\data`.

### C++ engine rebuild on Windows (MSVC + CUDA 13.1, `sm_89`)
`vcvars64.bat` is broken on this machine ("The system cannot find the path specified" / missing `stddef.h`). Use a `.bat` file that sets env explicitly:
- MSVC root: `C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Tools\MSVC\14.44.35207` (verify exact edition folder via `dir` if different).
- Windows SDK: `10.0.26100.0` under `C:\Program Files (x86)\Windows Kits\10`.
- Set `INCLUDE` to MSVC `include`, SDK `Include\10.0.26100.0\ucrt`, `um`, `shared`, `winrt`.
- Set `LIB` to MSVC `lib\x64`, SDK `Lib\10.0.26100.0\ucrt\x64` and `um\x64`.
- Add Visual Studio `Common7\IDE` + CMake `bin` + Ninja to `PATH`.
- Configure (prefer fresh build dir `D:\Fastel\build\engine-win-cuda-v2` to preserve working `bin` until verified):
```
cmake -S D:/Fastel/engine -B D:/Fastel/build/engine-win-cuda-v2 -G Ninja ^
  -DCMAKE_BUILD_TYPE=Release -DGGML_CUDA=ON ^
  -DCMAKE_CUDA_COMPILER=D:/CUDA/v13.1/bin/nvcc.exe ^
  -DCMAKE_CUDA_ARCHITECTURES=89-real ^
  -DCMAKE_C_COMPILER=cl -DCMAKE_CXX_COMPILER=cl
cmake --build D:/Fastel/build/engine-win-cuda-v2 --target fastel_cli
```
Then copy new `fastel_core.dll` / `fastel_cli.exe` outputs into app Debug/Release runner folders after verifying they load.

### `fastel_cli` quick benchmark / chat
```bash
export PYTHONIOENCODING=utf-8
CLI="D:\Fastel\build\engine-win-cuda\bin\fastel_cli.exe"
"$CLI" --version
# Use training/verify_web_and_unc.py run_chat() for structured prompts (passes UTF-8 args cleanly).
```

---

## 8. Training state & scripts
- Training scripts in `D:\Fastel\training\` (`verify_web_and_unc.py`, `clean_utf8_eval.py`, `PHASE2_ALL_DONE.json`, etc.).
- Environment: 8 GB VRAM cap → QLoRA (4-bit NF4 base + LoRA), gradient checkpointing; models/checkpoints on `D:`.
- User preference for multi-hour jobs: launch detached via PowerShell `Start-Process` (so 2h Bash limit never kills it), write status/metrics JSON, report once at completion with real numbers — never poll with sleeps or fabricate intermediate results.
- Immediate data follow-up available: `training\data\cleaned\` removes `"No_answer."` rows; adding 10–20 explicit `"Fastel nədir?"` → accurate Fastel LLM brand answer examples would fix the 1/6 identity miss. A corrective SFT pass on `fastel-4b-unc` (cleaned mix, short LR low, 1 epoch or partial) is the candidate next training step, but **confirm priority vs UI with user** given hackathon deadline.

---

## 9. Git status & safety
- Branch HEAD: `e93c7d9 Add testing-only license notice to README header`.
- Many modified/untracked files (our model_store, app_paths, chat_controller, fastel_cli UTF-8 fix, engine CMake changes, app screens, tools) are **intentionally uncommitted**.
- `engine` contains llama.cpp submodule/gitlink with a local clang19 compatibility patch — do NOT run `git checkout` / `git submodule update --force` on it, and do NOT stage the gitlink change blindly.
- If user later asks to push for judges: review `git status` and diff carefully, never force-push, never touch Ollama or `.qoder`.
