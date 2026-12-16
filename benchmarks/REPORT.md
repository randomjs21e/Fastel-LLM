# FastLLM Benchmark Hesabatı

**Tarix:** 16 dekabr 2026  
**Cihaz:** Intel Core i7-13620H (10 fiziki nüvə / 16 thread), 16 GB RAM, NVIDIA RTX 4060 Laptop 8 GB (Vulkan), Windows  
**Mühərrik:** FastelCore v0.3.0 (llama.cpp commit `196ccf4` + Edge0 aşağı-RAM runtime + Vulkan backend)  
**Metod:** `fastel_cli bench <model> --ctx <N> --tokens 48` (eyni prompt, temperature 0.2, seed 42, 48 token hədəf).  
**Model:** `edge0-recover-q4_k_m.gguf` — Edge0-8B-A1B-preview Q4_K_M (4,823,894,848 bayt = 4.49 GiB ≈ 4.82 GB onluq; 24 lay, 128 ekspert, top-8, bailingmoe3); `gemma-3-4b-it-Q4_K_M.gguf` (~2.5 GB, gemma3).

**Prefill sütunu:** Bu ölçmələrdə prefill sürəti ayrıca qeydə alınmayıb, ona görə cədvəllərdə və `benchmarks/results.csv` faylında `prefill_tps` sütunu `NA`-dır.

## 1. Əsas nəticələr — GPU (Vulkan, RTX 4060 8 GB, avtomatik seçim)

| Model / konfiqurasiya | İlk token (ms) | Decode (tok/s) | Prefill (tok/s) | Pik RSS | Working-set limiti |
|---|---:|---:|---:|---:|---:|
| **Edge0-8B-A1B — GPU · 2 GB limit (avtomatik)** | **811** | **35.44** | NA | **2.00 GB** | 2.00 GB |
| Edge0-8B-A1B — GPU · 2 GB limit (təkrar ölçmə) | 967 | 39.78 | NA | 2.00 GB | 2.00 GB |
| Edge0-8B-A1B — GPU · 1.5 GB limit | 799 | 38.51 | NA | 1.50 GB | 1.50 GB |
| **Gemma 3 4B — GPU · avtomatik** | **291** | **48.05** | NA | **2.45 GB** | 3.17 GB |

- GPU rejimində Edge0-8B CPU ilə müqayisədə **2.7–3.0×** sürətlidir (13.17 → 35.44–39.78 tok/s), RAM isə 2 GB limitdə qalır.
- Gemma 3 4B CPU-da 10.90 tok/s idi; GPU ilə **48.05 tok/s** (**4.41×**).
- Qeyd: ilk dəfə GPU şaderləri kompilyasiya olunarkən ilk cavab gec ola bilər (~20–60 s); sonrakı işə salmalarda sürətli olur (ölçmələr isti vəziyyətdədir).
- GPU seçimi avtomatikdir: diskret GPU (NVIDIA) tapılarsa `GGML_VK_VISIBLE_DEVICES` təyin olunur; əks halda CPU.
- **GPU xam sənəd qeydi:** GPU rəqəmləri `benchmarks/results.csv` sətirlərində saxlanılıb; ayrıca xam log faylı (`raw.txt`) repoda yoxdur.

## 2. CPU fallback nəticələri (Edge0-8B-A1B)

| Konfiqurasiya | İlk token (ms) | Decode (tok/s) | Prefill (tok/s) | Pik RSS | Working-set limiti |
|---|---:|---:|---:|---:|---:|
| 1.5 GB limit | 3333 | 11.26 | NA | 1.50 GB | 1.50 GB |
| 2 GB limit (avtomatik) | 3639 | 13.17 | NA | 2.00 GB | 2.00 GB |
| 2.5 GB limit | 2797 | 15.59 | NA | 2.50 GB | 2.50 GB |
| Limitsiz | 2353 | 20.34 | NA | 4.87 GB | — |
| 2 GB limit, ctx 8192 | 2789 | 14.59 | NA | 2.00 GB | 2.00 GB |

### Çoxnövbəli söhbət (KV prefix reuse, CPU)

| Addım | İlk token (ms) | Decode (tok/s) | Prefill (tok/s) |
|---|---:|---:|---:|
| 1-ci cavab | 3881 | 4.30 | NA |
| 2-ci cavab (əvvəlki KV təkrar istifadə) | 935 | 10.70 | NA |

## 3. Digər modellər (CPU müqayisə)

| Model | Konfiqurasiya | İlk token (ms) | Decode (tok/s) | Prefill (tok/s) | Pik RSS |
|---|---|---:|---:|---:|---:|
| Gemma 3 4B (Q4_K_M) | CPU · avtomatik | 616 | 10.90 | NA | 3.17 GB |
| Gemma 3 1B (Q4_K_M) | CPU · avtomatik | 359 | 27.70 | NA | 0.96 GB |
| FastLLM 2.3 Lite 1B (Q4_K_M) | CPU · avtomatik | 334 | 32.41 | NA | 1.03 GB |

- **FastLLM 2.3 Lite 1B:** 48 token hədəfinə çatmadan EOS səbəbilə **35 tokendə** dayanıb (decode 32.41 tok/s).

## 4. Sistem promptu və keyfiyyət yoxlaması

Yeni sistem promptu ilə (`cüt = even`, kod/riyaziyyat qaydaları, Azərbaycanca cavab):
- Gemma 3 4B: *"Python-da siyahıdakı cüt ədədləri tapan qısa funksiya yaz"* → düzgün `[num for num in numbers if num % 2 == 0]`.
- Edge0-8B: eyni sual → düzgün `[x for x in siyah if x % 2 == 0]`.
- Gemma 3 4B: `25*48` → 1200 addımlarla düzgün.

## 5. 35B referans məlumatı (Edge0 tədqiqat qovluğundan)

Bu rəqəmlər `SABAHIN ALIMLERI/neticeler/edge0-slots-cpu.jsonl` faylından və Edge0 sənədlərindən götürülmüşdür; hazırkı FastLLM tətbiqində 35B modeli hələ aktiv deyil.

| Model / mühərrik | Şərt | Decode (tok/s) | RSS |
|---|---|---:|---:|
| Edge0-35B, Edge0 native, 4 slot | CPU, predicted | 4.62 | 2.89 GB |
| Edge0-35B, Edge0 native, 8 slot | CPU, predicted | 5.37 | 3.19 GB |
| Edge0-35B, Edge0 native, 16 slot | CPU, predicted | 6.77 | 3.77 GB |
| Edge0-35B, Edge0 native, 32 slot | CPU, predicted | 7.93 | 4.95 GB |
| Edge0-35B, Edge0 native, 64 slot | CPU, predicted | 6.20 | 6.01 GB |
| Edge0-35B, llama.cpp CPU | `-ncmoe 40` | 6.09 | — |
| Edge0-35B, llama.cpp Vulkan hybrid | dense GPU, ekspert CPU | 11.35 | — |
| Edge0-8B, Edge0 Windows reference | i7-14700K + RX 9070 GRE | 44.8 | ~1–2 GB + VRAM |

## 6. Qeydlər

- GPU build LunarG Vulkan SDK 1.4.363.0 ilə qurulub; `FastLLM` paketinə Vulkan `fastel_core.dll` daxildir, Windows-da `vulkan-1.dll` sürücü ilə gəlir.
- İlk model yüklənməsi (mmap/repack + GPU pipeline) ~20–45 saniyə, ilk GPU cavabı (şader kompilyasiyası) uzun ola bilər; sonrakı istifadə sürətlidir.
- CPU fallback rəqəmləri də saxlanılıb (GPU olmayan cihazlar üçün).
- Rəqəmlər cihazdan cihaza dəyişir; telefonlarda daha aşağı olacaq.
- Xam məlumatlar: `benchmarks/results.csv` (GPU üçün ayrıca xam log faylı saxlanılmayıb).
