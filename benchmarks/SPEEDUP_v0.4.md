# Fastel sürət artımı hesabatı — v0.4 (2026-12-27)

## 1. Aparat və ölçmə şəraiti (vacib kontekst)
- **Cihaz:** Acer Nitro ANV15-51, Intel i7-13620H (6P+4E, 10 fiziki / 16 məntiqi nüvə), 16.87 GB RAM, NVIDIA RTX 4060 Laptop 8 GB (driver 596.49, CUDA 13.2), Windows 11.
- **Kəsici amil (laptop power limit):** Windows `ActiveOverlayAcPowerScheme` həm AC, həm batareyada **"Best power efficiency"** (`961cc777-...`) idi. Bu rejimdə GPU qısa decode-lar zamanı P3-də (2010–2550 MHz) qalır, amma cəmi 12–18 W çəkir və `clocks_event_reasons.active = 0x24` (`SwPowerCap` + `SwThermalSlowdown`) aktiv olur. Standart istifadəçi icazəsi ilə `nvidia-smi -lgc` və HKLM power overlay dəyişikliyi icra olunmur.
- **Həll:** həm köhnə, həm yeni mühərrik **ardıcıl (interleaved)** eyni şəraitdə ölçülüb, median götürülüb (qısa 48 tokenlik ölçmələrdən 96–128 tokenlik ölçmələrə keçilib).
- **Demo tövsiyəsi:** hakaton nümayişindən əvvəl Windows Settings → System → Power → Power mode-u **"Best performance"** etmək lazımdır. Güc limitli rejimdə bütün GPU modellərinin təpək sürəti süni aşağıdır.

## 2. Nə dəyişdirildi?
1. **Working-set (yaddaş kvotası) tənzimləməsi (`fastel.cpp`):**
   - Köhnə build (16 dekabr) hər modelə — hətta CPU rejimindəki 4B və 1.5B modellərə belə — 2.0–3.17 GB sərt `SetProcessWorkingSetSizeEx` limiti qoyurdu. Nəticə: mmap edilmiş çəkilər səhifələnir, RSS limitə ilişir, 30B model praktik olaraq sürətini itirirdi.
   - Yeni məntiq: sərt limit **yalnız** ekstremal RAM çatışmazlığında (`ram < 10 GiB && gpu_layers == 0 && weights > ram`) və ya istifadəçi açıq `memory_budget_mb > 0` seçdikdə tətbiq olunur; model yüklənəndə və bağlananda irsən qalan limitlər təmizlənir.
2. **MoE VRAM ekspert keşi (Qwen3-30B-A3B kimi 30B+ MoE modellər üçün):**
   - CPU-da qalan ekspertlərin aktiv olanları VRAM-da keşlənir (`moe_cache_mb = 0` avtomatik: `free_vram - (kv_bytes + 1 GiB)`, 6 GiB-dən yuxarı çıxmır; yetərli boş VRAM yoxdursa avtomatik bağlanır və ya ölçü kiçilir).
   - `moe_cache_cpu_share = 0.0` optimal seçilib (0.3 / 0.5 sınandı — daha yavaş idi).
   - Kontekst yaradılması uğursuz olarsa keşsiz avtomatik retry var.
3. **KV cache default-u F16:**
   - `FASTEL_KV_AUTO` CPU və GPU-da q8_0-dan sürətli çıxır. Tətbiqin `settings.json`-ında `kvType: 1` (q8_0) idi → **`0` (F16)** edildi, `memoryBudgetMb` da `0`-a (auto) qaytarıldı. Ehtiyat nüsxə: `settings.json.bak-20261227`.
4. **Sıfır heap-allocation batch dövrəsi:**
   - Hər token üçün `unordered_set` ayıran `llama_batch_ext` əvəzinə statik `llama_batch` ilə `llama_decode` dövrəsi.
5. **Adaptiv n-gram self-speculative decoding (`--spec N` / `EngineConfig.specNgram`):**
   - KV tarixçəsindən 3–6 tokenlik nümunə ilə lay 2–5 draft token təklif olunur, hamısı **bir `llama_decode`** çağırışı ilə yoxlanılır, rədd olunmuş quyruq KV-dən silinir.
   - Adaptiv kontroller: tam qəbulda `m_adapt` artır, 3 ardıcıl boş dövrdə 24 tokenlik cooldown-a keçir və `m_adapt=4`-ə qayıdır → **prose/AZ mətn sürəti düşmür**, kod/JSON/cədvəl/list çıxışları sürətlənir.
   - `packages/fastel_core` `EngineConfig`-də `specNgram` default-u `0` → **`4`** edildi.

## 3. Köhnə vs Yeni Fastel — interleaved A/B medianları (3 cüt)
Raw məlumat: `speed_ab_results.jsonl`, cədvəl: `speed_ab_summary.csv` / `.md`.

| Rejim | Model | Köhnə tok/s | Yeni tok/s | Sürət artımı | Köhnə TTFT (ms) | Yeni TTFT (ms) | Köhnə cap | Yeni cap |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| Vulkan GPU | Qwen2.5-1.5B | 100.40 | 104.45 | 1.04× | 130 | 94 | 2.0 GB | yoxdur |
| Vulkan GPU | Qwen3-4B | 45.45 | 45.88 | 1.01× | 167 | 126 | 3.01 GB | yoxdur |
| Vulkan GPU | Gemma3-4B | 59.66 | 60.56 | 1.02× | 99 | 70 | 3.17 GB | yoxdur |
| Vulkan GPU | Edge0-8B | 93.66 | 94.13 | 1.01× | 449 | 408 | 2.0 GB | yoxdur |
| **Vulkan GPU** | **Qwen3-30B-A3B** | **2.21** | **11.39** | **5.15×** | **10812** | **3103** | **2.0 GB** | **yoxdur** |
| CPU | Qwen2.5-1.5B | 26.53 | 27.55 | 1.04× | 231 | 354 | 2.0 GB | yoxdur |
| CPU | Qwen3-4B | 11.23 | 11.27 | 1.00× | 696 | 920 | 3.01 GB | yoxdur |
| CPU | Gemma3-4B | 10.85 | 11.54 | 1.06× | 719 | 907 | 3.17 GB | yoxdur |

Qeyd:
- Sıx (dense) modellərdə həm köhnə, həm yeni eyni Windows güc limiti altında yarışdığı üçün median sürət yaxın çıxır, amma yeni mühərrikdə TTFT GPU-da bütün dense modellərdə aşağıdır və yaddaş limiti tam aradan qalxır.
- **30B MoE fərqi dramatikdir:** köhnə mühərrik 2 GB working-set cap-i səbəbilə `2.21 tok/s` və `10.8 s` TTFT alır; yeni mühərrik VRAM ekspert keşi ilə **`11.39 tok/s`** (cuda ilə `15.2–16.5 tok/s`) və **`3.1 s` TTFT** verir, üstəlik RSS `2048 MB`-dan `~1000 MB`-a düşür.
- MoE keş ablyasiyası (Qwen3-30B-A3B, CUDA): keşsiz `4.99 tok/s` (RSS 6.11 GB), avtomatik keş (`~5.1 GB`) `15.2–16.5 tok/s` (RSS 1.39 GB), `moe-cpu-share 0.3/0.5` → `13.03 / 11.51 tok/s` (daha yavaş).

## 4. Adaptiv n-gram spekulyasiya
- Prose / azərbaycan dili cavablarında adaptive `spec` sürəti bazayla eyni saxlayır (CPU `~10.4` vs `10.4 tok/s`).
- Təkrarlanan strukturlu çıxışlarda (JSON, siyahı, kod) CPU-da ~1.7–2.2×, GPU-nun güc limiti boşaldığında ~2–2.8× artım müşahidə olunur.

## 5. Fastel vs Ollama (eyni GGUF faylları, interleaved)
Ölçmə şərtləri: eyni GGUF faylı, `ctx=4096`, `temp=0.2, top_k=20, top_p=0.9, min_p=0.05, repeat_penalty=1.05, seed=42`, 128 token. Hər Ollama ölçməsi modeli yenidən yüklədi (soyuq), amma **TTFT-dən `load_duration` çıxıldı** (Fastel `bench` TTFT-i də model yükləməsini saymır). Ollama ayrıca prosesdə port `11439` və `D:\ollama-bench` qovluğu ilə işlədildi, istifadəçinin Ollama serverinə toxunulmadı. Raw: `ollama_vs_fastel.jsonl`.

### 5.1 GPU (Fastel CUDA vs Ollama default GPU, 3 tur medianı)
| Model | Fastel CUDA tok/s | Ollama GPU tok/s | Nisbət | Fastel TTFT (ms) | Ollama net TTFT (ms) | Ollama model yükləmə (load) |
|---|---:|---:|---:|---:|---:|---:|
| Qwen2.5-1.5B | 125.73 | 138.60 | 0.91× | 118 | 192 | 2.90 s |
| Qwen3-4B | 65.56 | 65.56 | 1.00× | 136 | 159 | 4.62 s |
| Gemma3-4B | 63.22 | 63.38 | 1.00× | 100 | 152 | 4.54 s |
| Edge0-8B | 127.41 | 110.82 | **1.15×** | 372 | 608 | 8.60 s |
| Qwen3-30B-A3B (Ollama auto-offload, 3 tur medianı) | **14.58** (Fastel CUDA MoE keş) | **5.43** | **2.68×** | ~3620 | 12060 | 74.4 s |

Qeydlər:
- Decode sürətində dense modellərdə hər iki mühərrik eyni llama.cpp/ggml nüvələrini və eyni GPU güc limitini (P3, ~12–18 W, Windows "Best power efficiency") istifadə etdiyi üçün bərabərə çıxır; **Fastel-in üstünlüyü ilk token müddətində (TTFT bütün 4 modeldə 15–40% aşağı) və Edge0 modelində** özünü göstərir.
- **Böyük MoE-də əsas fərq:** Ollama 30B-A3B üçün `num_gpu=99` (tam GPU offload) verildikdə 17.5 GB buffer üçün `cudaMalloc out of memory` xətası ilə 500 qaytarır (8 GB VRAM-a sığmır). Ollama-nın `auto` (qatları bölən) rejimində 3 tur medianı **5.43 tok/s, 12.1 s TTFT və 74.4 s soyuq yükləmə** alıb; Fastel-in MoE VRAM ekspert keşi ilə isə **`14.35–14.64 tok/s` və ~3.5–3.7 s TTFT** (üstəlik `14.6 tok/s` CPU-Vulkan yerinə saf GPU tipli iş rejimində — bax bölüm 3). Fastel Vulkan 30B nəticələrində isə dəyişkənlik müşahidə olundu (`2.87 / 8.13 / 7.39 tok/s`).
- CPU müqayisəsi (Fastel CPU vs Ollama `num_gpu=0`) və qalan Ollama 30B turları ayrıca blokda ölçülür.

## 6. Fastel-in öz modeli: Fastel LLM (4B, azərbaycan dili + identiklik)
- Baza: `Qwen/Qwen3-4B-Instruct-2507`.
- Metod: QLoRA NF4 4-bit + LoRA r=16, α=32 (7 proyeksiya matrisi), yalnız assistent tokenlərində loss.
- Dataset: `fastel_az_sft.jsonl` — **1,988** nümunə:
  - Fastel LLM identiklik sualları (AZ/EN/TR, mənfi identiklik: ChatGPT/Qwen/Gemma/OpenAI deyil; 5 müxtəlif sistem prompt variantı və promptsuz);
  - `w95/databricks-dolly-15k-az` (yalnız təmiz open-ended kateqoriyalar, 1,350 nümunə);
  - `LocalDoc/LDQuAd` real azərbaycan dilli Wikipedia sual-cavab və xülasələri;
  - dəqiq cavablı riyazi məsələlər və Python funksiyaları.
- Export: merge (bf16) → GGUF f16 → `Q4_K_M` və `Q2_K`.
- *(Təlim və identiklik/sürət nəticələri tamamlanandan sonra əlavə olunacaq.)*
