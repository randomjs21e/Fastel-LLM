# Fastel model plan — 2026-12-31 (qərar qeydləri, icra gözləmədə)

> Status: PLAN — user təsdiqi gözlənilir. Heç bir endirmə/silmə/build başlamayıb.

## 1. Dəstəklənən modellər (kurasiya olunmuş, hər birinə ayrıca "resept")

| Slot | Model | HF fayl / ölçü | Qeyd |
|---|---|---|---|
| Qwen 30B-A3B | Qwen3-30B-A3B-Instruct-2507 (30.5B total / 3.3B active, 48 lay, 128 ekspert top-8) | UD-Q4_K_XL **17.69 GB** (Q3_K_XL 13.83; mövcud Q2_K_XL 11.79 GB keyfiyyəti korlayır → silinəcək) | 3.3B active — "3-4B active" bu sinifdir |
| GPT-oss 120B | gpt-oss-120b (117B / ~5.1B active) | MXFP4 **63.39 GB** (artıq var) | SSD streaming showcase |
| GLM | **GLM-4.7-Flash** (31.2B, glm4_moe_lite, 47 lay, 64 ekspert top-4 + shared, 202K ctx) | UD-Q4_K_XL **17.52 GB** (Q3_K_XL 13.78; IQ2_M 10.99) | işlək GLM slotu |
| GLM (ağır, opsional) | GLM-4.5-Air (110B-A12B, 46 lay, 128 ekspert top-8, 131K ctx) | UD-Q2_K_XL 47.44 GB / IQ2_XXS 42.68 GB | 12B active → yavaş olacaq |
| GLM 200B (opsional) | GLM-4.7-REAP-218B-A32B (218B total / 32B active) | Q2_K 79.83 GB, Q3_K_S 94.31 GB | 32B active → 16 GB RAM + 8 GB VRAM-də praktik deyil; yalnız nümayiş |
| 70-80B sinfi | **Qwen3-Next-80B-A3B-Instruct** (80B total / 3B active, 48 lay, 512 ekspert top-10, 262K ctx) | UD-Q2_K_XL **30.13 GB** (IQ2_XXS 26.21) | "70-80B amma 3B active" — bizim maşına uyğun |
| Qwen (əlavə, opsional) | Qwen3.6-35B-A3B-MTP / Qwen4-35B-A3B | 3.6: UD-IQ2_M 11.88 / Q3 17.1 / Q4 22.66 GB; Qwen4: UD-IQ2_XXS 23.92 GB | yeni, MTP head var |
| DeepSeek (SONDA) | DeepSeek V4.1 Flash (1214, 763B, deepseek41) | IQ1_S **103.84 GB** (5 hissə); IQ1_M 121.05; IQ2_XXS 138.81 | disk/kalibr; LocalMaxxer resepti tətbiq olunacaq (aşağıda) |

## 2. Telefon seqmenti (2 həqiqi + 1 opsional flagship)
- **Gemma 4 E2B-it** (2.3B effective / 5.1B total, 140+ dil, 128K ctx, Apache-2.0): Q4_K_M **3.11 GB** + MTP head 0.10 GB → 6-8 GB RAM telefonlar üçün.
- **Gemma 4 E4B-it** (4.5B effective / 8B total, 140+ dil, 128K ctx, Apache-2.0): Q4_K_M **4.98 GB** + MTP head 0.10 GB → 8 GB+ RAM, əsas telefon modeli.
- Opsional flagship 7-8B: mövcud **Qwen3-8B Q4_K_M 5.03 GB** (12-16 GB RAM telefon, CPU-da yavaş) və ya Gemma 4 12B QAT q4_0 6.98 GB (16 GB flagship, yavaş).
- **LFM2.5-1.2B ləğv:** dilləri EN/AR/ZH/FR/DE/JA/KO/ES — Türk/AZ yoxdur.
- Köhnə Gemma 3n E2B/E4B kartları Gemma 4 E2B/E4B ilə əvəzlənir (Gemma 3 4B abliterated sansürsüz 4B kimi qalır).

## 3. Mühərrik qərarı
- FastelCore (llama.cpp CPU fork) 2025 submodule-i 2026 arxitekturalarını (qwen3_next, glm4_moe_lite, gemma4, qwen4exp, deepseek41, MTP) və SSD ekspert streaming-i dərhal dəstəkləmir → 5 gündə özümüzə yazmaq real deyil.
- Təklif: **tandem.cpp** (MIT, llama.cpp 2026-12-05 bazası, Windows, MoE>VRAM/RAM üçün SSD streaming + hot-expert VRAM cache + CPU paralel + MTP/draft, OpenAI API server) fork-u → "Fastel Server/Engine"; telefon üçün həmin llama.cpp 2026 ağacından arm64-v8a build. FastelCore fallback olaraq qalır.
- P0 gate: tandem.cpp rəsmi Windows release zip-i ilə mövcud Qwen3-30B Q2_K_XL və gpt-oss-120b ölçülməsi (heç nə build etmədən). Bizim baseline: 22.6 tok/s / ~1.2 tok/s. Qazanmasa → ik_llama.cpp və ya FastelCore.
- AirLLM / naməlum "Jolliberry" seçilmir (AirLLM = Python layer-wise disk offload, yavaş).

## 4. DeepSeek + LocalMaxxer resepti ("yadda qalsın")
DeepSeek V4.1 Flash üçün LocalMaxxer resepti tam köçürüləcək (son mərhələdə):
1. **3 pilləli yaddaş:** VRAM (dense body + KV + hot expert slots) + RAM (isti ekspertlər, core/heat/sense priorları) + NVMe SSD (qalan ekspertlər; O_DIRECT, 1 MB parçalar, 4 oxuyucu + 2 prefetcher).
2. **GPU+CPU eyni layda paralel:** GPU keşdəki ekspertləri, CPU host-dakıları hesablayır, nəticələr toplanır.
3. **Turbo = (a) drafter** (15/23/31/37 lay hidden state tap → 8 token təklif, target bir batch-də yoxlayır) **+ (b) standins** (low-rank RANK=4→2 itkili ekspert təxmini; SSD oxumalarının əvəzi; Turbo ON real modelə token-eynil deyil) **+ (c)** KV prefix snapshot (`starts.bin`/`opening.bin`), hot-expert prior siyahıları, loop detector.
4. Sürət: Turbo OFF 1-3 tok/s, Turbo ON 15-20 (pik 30). Tələblər: ≥6.5 GiB boş VRAM, 16 GB RAM, 236 GB NVMe (bizdə IQ1_S 103.84 GB minimal kvant).

## 5. Disk planı (2026-12-31: D: boş 93.2 GB)
- Silinməyə namizəd (icazə ilə): `training/dist-fastel-app` 22.18 GB, `dist-fastel-app-v2` 20.38, `dist-fastel-app-v3` 20.38, `dist-fastel-think` 20.38 (köhnə training intermediate-ləri), `_archive/` 17.17 GB; köhnə modellər: Qwen3-30B Q2_K_XL 11.79, Qwen2.5-7B 4.68, Edge0 4.82, fastel-4b-app/think 5.44, Gemma 3n E2B/E4B 7.57 → ~130 GB azad olur.
- Endirmə sırası: Qwen3-30B Q4_K_XL → GLM-4.7-Flash Q4_K_XL → Qwen3-Next-80B Q2_K_XL → Gemma 4 E2B/E4B → (opsional Qwen3.6-MTP / Qwen4 / GLM-4.5-Air) → DeepSeek IQ1_S ən sonda.

## 6. Agent swarm planı (təsdiqdən sonra)
1. Engine swarm: tandem.cpp fork + Windows CUDA build + "Fastel Server" + profil runner.
2. Big-model swarm: endirmə + hər model üçün parametr taraması (ngl, cpu-moe, moe-cache-mb, cpu share, batch/ubatch, fa, kv, ctx, MTP/draft) → ölçülmüş pasport.
3. Phone swarm: Gemma 4 E2B/E4B + arm64 build + emulator test + kataloq kartları.
4. App/API swarm: Flutter kataloq/RemoteApi model id-ləri, Fastel Server API (11435), model profilləri.
5. DeepSeek swarm (sonra): disk azadlandıqdan sonra endirmə + LocalMaxxer reseptinin portu.
Qayda: build/endirmə paralel, benchmark-lar yalnız təkbaşına, AC, 3 ölçmə medianı.
