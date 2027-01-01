# İki Variant Planı (Fastel LLM) — 2026-12-29

Hədəf: **iki rəsmi model variantı** — eyni mühərrik, iki hədəf cihaz sinfi.

| Variant | Baza | Kvant | Hədəf cihaz | Texniki ehtiyat |
|---|---|---|---|---|
| **Fastel-Lite** (aşağı hardware) | Gemma 3n E2B | Q3_K_M / Q4_K_S (~2.2–2.5 GB) | 4–6 GB RAM telefon, GPU-suz/əsas laptop | thinking var |
| **Fastel-Standard** (yaxşı cihaz) | Gemma 3n E4B | Q4_K_M (4.5 GB) | 8 GB+ VRAM (RTX 4060), 12 GB+ RAM | daha keyfiyyətli |

Mövzular: AZ dil stil + kimlik = LoRA ilə; faktiki cavablar = alətlər/RAG ilə (model yaddaşına yüklənmir).

## Fazalar

### F0 — Baza qərarı (bu gün, bitdi)
- E2B + E4B yükləndi, mühərrikdə işləyir, thinking təsdiqləndi. Edge0 saxlandı (kənar, "Experimental").
- Qərar nöqtəsi: Qwen3-4B base **müəllim/model müqayisə** kimi saxlanıla bilər (indi diskdə yoxdur — istəsək yenidən endirilir).

### F1 — Dəqiq ölçmələr (AC adaptor ilə, ~1 saat)
1. `tool/probe_base_models.dart` + `eval_speed_matrix.ps1` E2B/E4B üzərində: tok/s, TTFT, RAM, VRAM; thinking on/off fərqi.
2. Aşağı-kvant namizədləri (E2B Q3_K_M, Q4_K_S) eyni setdə — Lite üçün hansı kvant "sürət/keyfiyyət dözümlü" həddidir.
3. Nəticə → `training/tier_benchmark.json`. Hər rəqəm AC + təkbaşına, model+güc qeyd ilə.

### F2 — Tələb olunan keyfiyyət meyarları (qəbul testləri)
Hər variant üçün baryerlər (base-dən pis olmamaq ŞƏRTİ ilə):
- Riyaziyyat: 40 yoxlanılmış sual, son cavab dəqiqliyi ≥ base −2%.
- `No_answer.`: 0 hal (əvvəlki Fastel-4b xətası — təkrarlanmamalıdır).
- AZ stil: 20 sabit promptda insan yoxlaması + orfoqrafiya xətası sayı base-dən yaxşı.
- Kimlik: 6 identity sualının 6/6 doğru cavabı.
- Hallüsinasiya: bilmədiyi 8 sualda "Dəqiq bilmirəm" balansı (çox da çox olmamalı).
- Sürət: Lite ≥ 60 tok/s (telefon/əsas) və Standard ≥ 40 tok/s (8GB GPU) — AC-də ölçülür.

### F3 — Data hazırlığı (1 gün paralel)
Mənbələr: `training/data/cleaned/` (təmizlənmiş) + yoxlanılmış yeni toplus:
1. Riyaziyyat 1200–1500 (cavab Python ilə yoxlanmış, AZ addımlı format).
2. Kod 600–800 (interpreter-də işlədilən testlə təsdiqli).
3. AZ danışığı/stil 700–900 (qısa, təbii, şablon-cümlə deyil).
4. Kimlik 150–200 (fərqli ifadələr, eyni cümlə təkrar YOX — Gemma parroting dərsi).
5. "Bilmirəm" balansı 300 (yalnız həqiqətən unknown suallar).
Qadağan: `No_answer.` literal, eski phase-2 mix-dəki zibil HTML datanı ümumi SFT-yə qarışdırmaq.
Hədəf: 3k–5k nümunə, sonra eyni data hər iki bazada sınaqdan keçir.

### F4 — QLoRA təlim (laptop 8GB, detach; ~40 dəq–1.5 saat/variant)
- `train_peft.py` bazada: unsloth 4bit pre-quantized checkpoint (`unsloth/gemma-3n-E2B-it-bnb-4bit`, E4B eyni).
- Hyperparametr dərsi: r=8–16, alpha=32, LR **2e-5–5e-5**, **1 epoch** (2-ci yalnız eval yaxşılaşsa), max-seq 1024, assistant-only loss.
- Hər epoch sonrası F2 testləri; pisdirsə adapter RƏDD (merge yox).

### F5 — Export + kvant
- `merge_and_export.py` → GGUF; **qəbul edilməyən** eksperimentləri dist qovluğuna yazma (qarışıqlıq olmasın).
- Lite: Q3_K_M + Q4_K_S; Standard: Q4_K_M (+ istəsək IQ4_XS sınama).
- ⚠ Risk yoxlaması F5-in əvvəlində: llama.cpp `convert_hf_to_gguf` Gemma3n PLE/altup dəstəyini bizim fork-da export-da da təsdiqləmək; PLE itirsə quality düşür → kiçik pilot ilə yoxla (1 LoRA → export → eyni 20 prompt).

### F6 — App inteqrasiyası
- `models/index.json` + `ModelStore` adları: "Fastel-Lite (2B)" və "Fastel-Standard (4B)" kimi; Windows tövsiyəsi Standard, Android tövsiyəsi Lite (DeviceAdvisor ramGb<6 → Lite).
- Katalogda sürət etiketləri F1-in **ölçülmüş** rəqəmləri ilə yenilənir (artıq "~70 CUDA" yazısı yox).
- Thinking preset: E2B/E4B üçün persona triggeri (sistem mesajına trigger cümləsi) — Ayarlarda "Düşünmə rejimi" açarı kimi (istəsən).
- Benchmark tab: canlı ölçmələr avtomatik (əsas) + statik istinad kimi etiketli saxla.

### F7 — Buraxılış zənciri
1. Windows: `flutter build windows --release` → installer qovluğu.
2. Android: `flutter build apk --release` (arm64) → E2B Lite endirilmə linki (GitHub release və ya HF).
3. Demo ssenarisi: sürət (tok/s canli), thinking, alətlər, yaddaş (persona).

## Qərar nöqtələri (səndən cavab istədiyim)
1. **Lite hədəfi telefonumu?** (4–6 GB RAM telefon istəyirsənsə E2B Q3_K_M ~2.2GB lazımdır və telefonda ~8–15 tok/s gözlənilir; yalnız "əsas laptop" üçündürsə Q4_K_S kifayətdir.)
2. **Thinking rejimi default harda açıq olsun?** (riyaziyyat/məntiq suallarında yaxşıdır, amma uzundur; default OFF + avtomatik-tövsiyə ON edə bilər.)
3. Müəllim kimi Qwen3-4B yenidən endirilsin? (damıtma data generasiyası üçün lazım ola bilər.)
4. Möhür: deadline ~2027-01-06. Təxmini yol: F1+F2 → 30 dek; F3 → 31 dek; F4–F5 → 1–3 yan; F6–F7 → 4–5 yan; 1 gün bufer.
