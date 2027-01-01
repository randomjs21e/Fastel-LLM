# Fastel LLM — Gündəlik iş jurnalı (2026-12-29 → 2027-01-01)

Dürüst xronologiya: nə edildi, nə alınmadı, nə ləğv olundu, nə yenidən başladıldı.
Bütün sürət rəqəmləri RTX 4060 Laptop 8 GB + i7-13620H + 16 GB RAM, AC, təkbaşına (build/endirmə yox) ölçülüb;
əks halda xüsusi qeyd olunub. Ətraflı fayllar: `AGENTS.md §3D`, `HANDOFF.md`, `swarm/reports/`, `swarm/profiles/`.

---

## 2026-12-29 (1-ci gün) — tətbiq skeleti, ilk 4B modellər, Android prototipi
- Layihə `D:\Fastel`-ə köçürüldü; Flutter tətbiqi + FastelCore (llama.cpp fork C++/CUDA, `dart:ffi`) + Windows desktop shell (frameless başlıq, sidebar).
- Android prototipi emulyatorda işlədi (`arm64-v8a` + `x86_64` `libfastel_core.so`), amma emulyator CPU-da ~1.7 tok/s — real telefon ölçüsü deyil.
- **Kritik bug:** Windows app səhvən CPU-only `fastel_core.dll` ilə build olunmuşdu (2.9 tok/s, 44 s TTFT) → CUDA DLL-ləri bundle edildi, TTFT 82–457 ms-ə düşdü.
- **Batareya throttling:** batareyada 13–17 tok/s, AC-də 60–73 tok/s → benchmark yalnız AC-də qaydası qoyuldu.
- Edge0-8B-A1B (MoE) app-də CPU-only ~5.4 tok/s, Türkcə cavab → "Experimental (CPU)" kimi gizlədildi.
- Fastel-4B-unc / Fastel-4B-SFT (QLoRA) hazırlandı; `No_answer.` problemi və corrective pass yoxlanıldı (təşviq edilmədi).
- Memory, persona, follow-up chips, auto-restore, onboarding əlavə olundu.

## 2026-12-30 (2-ci gün) — öz modellər, KV snapshot, API hub, sansürsüz Gemma, 7–8B pivot
- **Öz dar model (kimlik + app + düzəlişlər, 28 fakt):** v1 (121 sətir) FAIL (10/14 sys, 9/14 nosys), v2 (289 sətir) FAIL (loss 0.81-də yarımçıq), **v3 (280 sətir, 4 epoch, lr 1e-4, bs 4, loss 0.0067) PASS 14/14 sys + 14/14 nosys**, live Agent PASS (calculator 482, note_add, write_file). Dərs: kiçik dar SFT tam konvergensiya tələb edir.
- **Fastel-4B (Thinking):** v1 `<think>` special token-ləri ilə FAIL (loss 0.047-də ilişdi, yanlış special token-lər çıxardı) → **v2 `[think]` adi BPE teqləri ilə PASS** (13/14 nosys, 11/14 qısa sys, loss 0.0027).
- **KV snapshot bank** (`fastel.cpp`): eyni söhbətə qayıdanda TTFT **440 → 116 ms (3.8×)**, lossless, `FASTEL_DISABLE_KV_SNAP=1` kill-switch.
- **Draft 0.6B spec** (`fastel_set_draft_model`, lossless): code-də 57.6 → 82.6 tok/s, amma AZ söhbətdə 35–40 vs 60 → default OFF.
- **Böyük MoE (FastelCore):** Qwen3-30B-A3B Q2_K_XL **22.6 tok/s** (MoE CPU payı 0.5 ən yaxşı; 0.0→19.0, 0.35→22.0, 0.70→21.4; CPU-only 10.5); gpt-oss-120b MXFP4 63.4 GB ~1.2 tok/s, TTFT 12.5 s.
- **Link/API hub:** URL-dən GGUF endirmə (HF `/blob/`→`/resolve/`), `RemoteEndpoint`/`RemoteApi` OpenAI client; `LocalApiServer` 11435 (OpenAI `/v1/*` + Ollama-native `/api/tags`, `/api/chat`, `/api/version`, `/api/show`, SSE, CORS, LAN `0.0.0.0` opsiyası; system mesajı yoxdursa Fastel personası + bilik bloku).
- **7–8B pivot:** istifadəçi 4B fine-tune-ları rədd etdi ("4B alınmır") → Qwen3-8B (41–44 tok/s, thinking, `/no_think`) əsas, Qwen2.5-7B (44 tok/s, AZ zəif) alternativ.
- **Sansürsüz Gemma 3 4B Abliterated** (Ollama `gemma3-abliterated:4b` ailəsi) 2.49 GB, **~50–52 tok/s** (`--fa on`), ən sürətli; thinking off, specNgram 0.
- Engagement: XP/səviyyə, gündəlik seriya, 8 nailiyyət, persona presetləri.
- Ollama və LocalMaxxer lisenziyaları (MIT) öyrənildi; fork fikirləri müzakirə olundu.
- **Etiraf:** 22 tok/s 30B üçün normal idi, amma 2-bit kvant AZ dilini korlayırdı; hər modelə uzun bilik bloku yapışdırmaq söhbəti qəribələşdirirdi → sonradan düzəldildi.

## 2026-12-31 (3-cü gün) — 7 modellik xətt, 2 mühərrik turniri, tuning, Fastel Server, app, telefon build
- GitHub axtarışı (llama.cpp MoE-offload forkları): `ewhacc/tandem.cpp`, `freriadoc/Avalon`, `ikawrakow/ik_llama.cpp`, `miltos22/llama-wackMall`, `DGuckert/llama.cpp-BELLS`, `synchopate/llama-modchip`, `sirfyyn/FastLocalExperts` və s. → bizə ən uyğunu tandem.cpp / ik_llama.cpp.
- **Yeni xətt (istifadəçi qərarı):** GLM-4.7-Flash, gpt-oss-120b, Qwen3-30B-A3B **Q4**, Qwen3-Next-80B-A3B Q2_K_XL, Gemma 4 E2B-it (telefon), Qwen2.5-7B; **DeepSeek V4.1 Flash təxirə ("sonra")**.
- **Silinmələr:** köhnə modellər (Qwen3-8B, Fastel-4B app/think, Gemma 3 4B abliterated, Gemma 3n E2B/E4B, Edge0, Qwen3-30B Q2_K_XL, köhnə Qwen2.5-7B) + köhnə `training/dist-fastel-*` eksportları (83 GB) → **125 GB azad**; 6 model endirildi (~73 GB), `models/index.json` yeniləndi.
- **Swarm orkestri:** 39 lane, 9 qrup, `swarm/registry.json`, protokol (`bench.lock`, `app.lock`, `models.lock`), `bench.py`.
- **Engine A — tandem.cpp v0.8.0 forku:** rəsmi Windows CUDA12 release binary + source clone + minimal rebrand (`fastel-engine-a` @ `2f6ab3a`, `fastel-server-a.exe`, MIT qorunub). Source CUDA build 119/361 obyektdə dayandı (fattn-mma ptxas çox yavaş) → **release binary işlədildi** (A03 paused).
- **Engine B — ik_llama.cpp forku:** clone `621fadbc`, CUDA 13.1 + MSVC 14.44 + Ninja; build ~2 saat (251 CUDA template; 138/516 → 509 `.obj` → link 21:48–21:50), rebrand `fastel-server-b.exe` (`fastel-engine-b` @ `92c6a3d`).
- **Təmiz pəncərə qaydası:** Engine B compile-ı dayandırıldı, emulyator söndürüldü → A05 ölçmələri: Qwen3-30B Q4 **42.14** (10.7/42.1/55.7), gpt-oss **1.78**, GLM **4.08**, Qwen3-Next **8.71**, Gemma 4 E2B+MTP **159**, Qwen2.5-7B **35.28** tok/s. (İlk smoke rəqəmləri build altında çirklənmişdi — yenidən ölçüldü.)
- **Engine B ölçmələri:** Qwen3-30B Q4 20.0/21.4 (load 55 s), GLM **14.65/11.51** (`-rea off` ilə), Gemma 4 E2B 90/85, Qwen2.5-7B **40.4**, Qwen3-Next 11.8/7.4 (load 153 s), gpt-oss ölçülmədi.
- **Tuning (Engine A):** GLM **4.08 → 16.18** (6-run median; `-rea off`, `-c 4096 -fa on -ctk q8_0 -ctv q8_0`, store/arena/layer_major/willneed env, CPU 0.5); Qwen3-30B soyuq **7.59 → 13.47 (+78%)**, isti 27.95–36.43 (median 27.95); Qwen3-Next **27.4** (soyuq 16.03, TTFT 2.25 s, load 4.7 s); gpt-oss **1.80 (+21%)**, soyuq TTFT 27.3 s; Gemma 4 E2B **112.9** (əvvəlki sessiya 145–159); Qwen2.5-7B **36.1**. Sessiyalar arası dəyişkənlik böyükdür (8.7 vs 27.4; 95–159) — konfiqlər yalnız eyni sessiyada müqayisə olunub.
- **Qərar (Q02):** Engine A 6 modeldən 5-də öndədir (yalnız Qwen2.5-7B-də B +11%) → **Engine A qalib**, Engine B forku silindi (hesabat/profillər saxlanılıb).
- **Fastel Server:** `fastel_server.py` launcher + 6 tuned profil + `--alias <key> --jinja`, port 11435, canlı test (health/models/chat).
- **App:** kataloq yeni xəttə keçirildi, köhnə istinadlar təmizləndi, real rəqəmlər kartlara yazıldı (`measured:true`), default endpoint `Fastel Server (yerli)`, `apiServerEnabled=false`, analyze 0, test 40+2, Release build 22:57.
- **Telefon:** llama.cpp `13deddea` NDK 28.2 / CMake 4.4.4 ilə `x86_64` + `arm64-v8a` `llama-cli`/`llama-server` build və paketləndi; arm64 baza generik `armv8-a`.
- **Emulyator testləri (P02/P03) ALINMADI:** 10+ cəhd, qemu xaricdən suspend/kill olundu (səbəb: Roblox/Hyperion + BlueStacks + sistem sleep 23:19–23:44); heç bir telefon tok/s yoxdur → `blocked`.
- Gecə wifi/kompüter qopması oldu; hər şey diskdə qaldı.

## 2027-01-01 (4-cü gün) — bərpa, keyfiyyət smoke, app-ə mühərrik inteqrasiyası, AGPL + GitHub push
- **Bərpa yoxlaması:** 6 model, `fastel_server/`, engine binary, app Release, ayarlar, swarm hesabatları bütöv; heç nə itməmişdi (yalnız registry-də A01/A02 statusları düzəldildi).
- **M04 keyfiyyət smoke** (4 sual × 6 model): Qwen3-30B, GLM, Qwen3-Next, gpt-oss → 4/4; Gemma 4 E2B thinking-on 96 tokeni reasoning-ə xərclədi (`content` boş) → `-rea off` ilə 4/4 düzgün (profilə əlavə edildi); Qwen2.5-7B 3/4 — AZ cavabı səhv ("Bərəcədər").
- **I05 — engine-in-app inteqrasiya:** `FastelServerManager` (6 profil, exe axtarışı, `/health` polling, mövcud serveri mənimsəmə), app açılanda **avtomatik start + qoşulma**, kart seçəndə serverin profillə dəyişdirilməsi, yüklənmə göstəricisi, bağlananda serverin öldürülməsi; Settings-də "Fastel Server (mühərrik · Engine A)" bölməsi. Engine `fastel_server\engine\` və `Release\engine\`-ə köçürüldü (self-contained Release).
- **Yoxlama:** analyze 0, test **47 keçdi + 2 skip**, Release build 57.3 s; canlı test (AC, `qwen3-30b-a3b`): app serveri **16.1 s**-də avtomatik başlatdı, chat **7.0 s**-də "Azərbaycanın paytaxtı Bakıdır.", pəncərə bağlananda `tandem-server.exe` də çıxdı, port 11435 boş.
- **Lisenziya AGPL-3.0-a dəyişdirildi** (əvvəlki Testing-Only; tarixçə `NOTICE`-də), README yeniləndi, bu jurnal yazıldı, repo GitHub `origin/main`-a push edildi (checkpoint).
- **Sürət optimallaşdırması hələ başlamayıb** — növbəti mərhələ (istifadəçi ilə məsləhətləşdikdən sonra).

---

## "Nələri təzədən başladıq / ləğv etdik" (dürüst siyahı)
- 4B öz fine-tune-lar: v1→v2→v3 yenidən; Thinking v1→v2; sonra 4B tamamilə rədd olundu və modellər silindi.
- Qwen3-8B əsas model seçimi → 7 modellik yeni xətt; Qwen3-30B Q2_K_XL (2-bit) → Q4_K_XL.
- Sansürsüz Gemma 3 4B → telefon üçün Gemma 4 E2B; köhnə Gemma 3n kartları silindi.
- Ollama / LocalMaxxer fork planları → ləğv; tandem.cpp vs ik_llama.cpp turniri.
- Engine B (ik_llama.cpp) → build edildi, ölçüldü, uduzdu, silindi.
- DeepSeek V4.1 Flash → təxirə ("sonra").
- Telefon emulyator testləri → 10+ cəhd, host səbəbindən bloklandı (telefon tok/s yoxdur).
- Benchmark rəqəmləri əvvəlcə build altında çirklənmışdi → təmiz pəncərədə yenidən ölçüldü.
- `bench.py` lock qüsuru (`--no-lock` lock faylını silirdi) aşkarlandı və düzəldildi.
- App əvvəl əl ilə `start_fastel.bat` tələb edirdi → indi mühərriki özü idarə edir.

## Dərslər
- Benchmark yalnız AC-də, təkbaşına, compile/download/emulyator olmadan; 3 median + soyuq/isti ayrı; sessiyalar arası dəyişkənlik böyükdür.
- GGUF `general.architecture` adları sürprizlidir: GLM-4.7-Flash = `deepseek2`, Qwen3-Next = `qwen3next`, Gemma 4 = `gemma4`.
- MoE-da `-rea off` (GLM, Gemma 4) cavabı birbaşa və ~2× sürətli edir; store/arena/layer_major/willneed env dəsti soyuq TTFT-ni kəskin azaldır.
- Windows-da MoE/LLM build-lərində `fattn-mma` ptxas saatlarla çəkə bilər — iki build-i paralel başlatmaq əvəzinə növbə ilə.
- Emulyator host-da Roblox/Hyperion işləyəndə etibarsızdır (qemu suspend) — ya Roblox bağlı olmalı, ya real cihaz.
