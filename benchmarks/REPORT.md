# FastLLM Benchmark Hesabatı

**Tarix:** 16–17 dekabr 2026  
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

## 7. Genişləndirilmiş model kitabxanası — yeni modellər (17 dekabr 2026)

8 model (6 yeni + Gemma 3 4B və Edge0-8B müqayisə üçün) eyni metodla
(`fastel_cli bench <model> --ctx 4096 --tokens 48`, GPU Vulkan avtomatik / CPU
avtomatik, hər rejimdə 2 ölçmə) yoxlanılıb.

İlk keçid (17:48–18:07, `extra_models_results.csv`) fon prosesləri (Roblox,
Firefox, Windows xidmətləri) səbəbindən aşağı çıxdı: 1.5B GPU 37–43, 4B GPU
29–38 tok/s. Aşağıdakı cədvəl 18:43–18:53-də eyni şəraitdə təkrarlanan
ölçmədir (`fastel_recheck_results.csv`, `raw_fastel_recheck.txt`); fərq
~5–60% arasında dəyişdi, yəni Windows-da fon yükü benchmark nəticələrinə çox
təsir edir.

| Model | Rejim | İlk token (ms) | Decode ort. (tok/s) | Aralıq (tok/s) | Pik RSS | Working-set limiti |
|---|---|---:|---:|---:|---:|---:|
| Qwen2.5-1.5B-Instruct | GPU · auto | 156 | 67.2 | 66.7–67.8 | 1.06 GB | 2.00 GB |
| Qwen2.5-1.5B-Instruct | CPU · auto | 738 | 22.4 | 21.6–23.1 | 1.12 GB | 2.00 GB |
| Qwen2.5-1.5B-abliterated | GPU · auto | 150 | 69.2 | 68.1–70.2 | 1.06 GB | 2.00 GB |
| Qwen2.5-1.5B-abliterated | CPU · auto | 616 | 20.4 | 19.5–21.3 | 1.12 GB | 2.00 GB |
| Qwen3-4B-Instruct-2507 | GPU · auto | 204 | 48.8 | 47.8–49.8 | 2.47 GB | 3.01 GB |
| Qwen3-4B-Instruct-2507 | CPU · auto | 1582 | 5.7 | 5.4–5.9 | 2.77 GB | 3.01 GB |
| Qwen3-4B-2507-abliterated | GPU · auto | 185 | 48.3 | 46.0–50.7 | 2.47 GB | 3.01 GB |
| Qwen3-4B-2507-abliterated | CPU · auto | 1440 | 4.6 | 4.6–4.7 | 2.77 GB | 3.01 GB |
| Gemma-3-4B | GPU · auto | 192 | 42.6 | 39.3–46.0 | 2.45 GB | 3.17 GB |
| Gemma-3-4B | CPU · auto | 1672 | 4.9 | 4.8–5.0 | 2.74 GB | 3.17 GB |
| Gemma-3-4B-abliterated | GPU · auto | 210 | 40.8 | 37.0–44.5 | 2.45 GB | 3.17 GB |
| Gemma-3-4B-abliterated | CPU · auto | 1754 | 5.0 | 4.8–5.1 | 2.74 GB | 3.17 GB |
| Edge0-8B-A1B | GPU · auto (2 GB) | 804 | 36.0 | 34.0–38.1 | 1.95 GB | 2.00 GB |
| Edge0-8B-A1B | CPU · auto (2 GB) | 2725 | 16.7 | 14.8–18.6 | 2.00 GB | 2.00 GB |
| Fastel-LLM-2.3-Lite | GPU · auto | 169 | 58.8* | 58.7–58.8 | 1.00 GB | 2.00 GB |
| Fastel-LLM-2.3-Lite | CPU · auto | 740 | 30.3* | 30.2–30.5 | 1.03 GB | 2.00 GB |

\* Fastel LLM 2.3 Lite cavabı EOS ilə tez bitir — GPU-da 30 token, CPU-da 42
token (48 əvəzinə).

## 8. Ollama ilə müqayisə (eyni GGUF fayllar, 17 dekabr 2026)

Ollama 0.40.22 (CUDA 13 runner, RTX 4060 Laptop 8 GB) quraşdırılıb, Fastel-in
yüklədiyi **eyni 8 GGUF faylı** `FROM <gguf>` Modelfile ilə Ollama-ya idxal
edilib (`fastel-test/*`). Prompt və parametrlər Fastel benchmarkı ilə eynidir:
`"Write a short paragraph about Baku in Azerbaijani."`, `num_ctx=4096`,
`num_predict=48`, `temperature=0.2`, `top_k=20`, `top_p=0.9`, `min_p=0.05`,
`repeat_penalty=1.05`, `seed=42`; GPU üçün `num_gpu=99`, CPU üçün `num_gpu=0`.
Hər mühitdən əvvəl model boşaldılıb, VRAM yoxlanılıb. Xam nəticələr:
`benchmarks/ollama_results.csv`, `benchmarks/raw_ollama.txt`.

| Model | Fastel GPU (tok/s) | Ollama GPU (tok/s) | GPU fərqi | Fastel CPU (tok/s) | Ollama CPU (tok/s) | CPU fərqi |
|---|---:|---:|---|---:|---:|---|
| Qwen2.5-1.5B-Instruct | 67.2 | 123.7 | Ollama 1.84× | 22.4 | 22.5 | bərabər |
| Qwen2.5-1.5B-abliterated | 69.2 | 120.7 | Ollama 1.75× | 20.4 | 18.7 | Fastel 1.09× |
| Qwen3-4B-Instruct-2507 | 48.8 | 55.4 | Ollama 1.14× | 5.7 | 8.0 | Ollama 1.41× |
| Qwen3-4B-2507-abliterated | 48.3 | 57.4 | Ollama 1.19× | 4.6 | 8.7 | Ollama 1.86× |
| Gemma-3-4B | 42.6 | 49.4 | Ollama 1.16× | 4.9 | 9.0 | Ollama 1.83× |
| Gemma-3-4B-abliterated | 40.8 | 51.8 | Ollama 1.27× | 5.0 | 9.1 | Ollama 1.83× |
| Edge0-8B-A1B | 36.0 | 111.5* | Ollama 3.09× | 16.7 | 8.5 | Fastel 1.96× |
| Fastel-LLM-2.3-Lite | 58.8* | 78.1* | Ollama 1.33× | 30.3* | 21.6* | Fastel 1.40× |

- **Edge0 (Ollama):** soyuq ilk GPU ölçməsi 2.87 tok/s (12.9 s yüklənmə + 16.7 s
  ilk eval/kompilyasiya), isti ölçmələr 113.53 və 109.54 tok/s (orta 111.5);
  Ollama modeli tam GPU-ya yerləşdirir (VRAM 4.81 GB). Fastel isə 2 GB
  aşağı-RAM rejimində (RSS 1.95 GB) 36.0 tok/s verir — buna görə fərq qismən
  fərqli yaddaş rejimidir. Fastel `--no-budget` ilə əvvəlki ölçmədə 35.1 tok/s
  (RSS 4.47 GB) göstərmişdi.
- **Fastel Lite:** Fastel 30 (GPU) / 42 (CPU) token, Ollama 43 (GPU) / 48, 40
  (CPU) token yaradıb (hamısı EOS ilə dayanıb); token sayı fərqli olduğu üçün
  müqayisə təxminidir.
- **Nəticə:** GPU-da Ollama (CUDA) Fastel-dən (Vulkan) 1.1–1.8× sürətlidir
  (Edge0-də tam GPU yerləşməsi ilə 3×); CPU-da nəticə qarışıqdır — Ollama 4B
  modellərdə ~1.4–1.9× sürətli, Fastel isə Edge0 və kiçik 1.5B modellərdə
  sürətli/ bərabərdir.
- **Windows sürətləndirməsi:** bu raundda Fastel mühərrikində heç bir
  optimallaşdırma edilmədi; əvvəlki kimi Vulkan backend istifadə olunur (CUDA
  backend yoxdur, CUDA Toolkit quraşdırılmayıb). `--kv f16` testi 1.5B modeldə
  74.9 → 84.9 tok/s (+13%) göstərdi, amma 4B modeldə 50.6 vs 51.8 tok/s
  (fayda yoxdur), ona görə default dəyişdirilmədi. GPU-da Ollama ilə fərqi
  bağlamaq üçün əsas yol CUDA backend ilə build etməkdir.
- **Hələ yüklənməyən modellər:** Qwen3-8B-abliterated-v2 (5.03 GB),
  Turkish-Llama-8B-Instruct (4.92 GB) və Qwen3-30B-A3B-abliterated (18.56 GB)
  kitabxanada HF linkləri ilə var, lakin bu hesabatda ölçülməyib (yaddaş
  məhdudiyyətinə görə lokal yüklənmədilər).

## 9. Windows CUDA təcrübəsi və mobil optimallaşdırma (17 dekabr 2026, axşam)

- **CUDA backend build:** CUDA 13.1 Toolkit (yalnız sm_89 / RTX 4060) ilə
  `GGML_CUDA=ON` build uğurla tamamlandı (`D:\LocalAI\build\engine-win-cuda`,
  `fastel_core.dll` 47 MB + `cudart64_13.dll`, `cublas64_13.dll`,
  `cublasLt64_13.dll`). İlk ölçmələr: Qwen2.5-1.5B-Instruct GPU **79–93 tok/s**
  (Vulkan: 46–75, Ollama CUDA: 124); Qwen3-4B-2507 GPU **45–54 tok/s**
  (Vulkan: 48–54, Ollama: 55). Nəticə: CUDA build işləyir, amma Fastel-in
  mövcud `llama_process` decode yolu və qrafik idarəetməsi səbəbindən Ollama
  səviyyəsinə çatmır; 4B-də Vulkan-dan əhəmiyyətli üstünlük yoxdur. 480 MB-lıq
  `cublasLt` DLL-i paketi böyütdüyü və aydın qazanc olmadığı üçün CUDA build
  release paketinə **daxil edilmədi** (yalnız təcrübə kimi qalır).
- **Mobil (Android) optimallaşdırmaları:** `edge0_runtime.cpp`-də Android üçün
  big.LITTLE performans klasteri seçimi (maks. tezliyin ≥75%-i, maks. 6 thread,
  əvvəl bütün 8 nüvə); telefonda default model **Qwen2.5-1.5B-Instruct** (ən
  sürətli, ~1.12 GB) edildi. Yenidən qurulmuş arm64 APK: CPU backend,
  `armv8.2-a+dotprod+fp16` + OpenMP. Real cihaz qoşulu olmadığı üçün telefonda
  ölçmə aparılmadı.
- **PocketPal müqayisəsi:** PocketPal `llama.rn` (llama.cpp b12292) üzərində
  işləyir və Android-də CPU + Adreno OpenCL GPU + Qualcomm Hexagon NPU
  offload-unu dəstəkləyir; bizim Android APK hələ yalnız CPU-dur. Ona görə
  GPU-lu telefonlarda PocketPal-ı ötmək üçün Vulkan/OpenCL backend lazımdır.
  Android Vulkan build konfiqurasiyası (MSVC host toolchain ilə) işlək hala
  gətirildi, amma kompilyasiya vaxtı çatmadığı üçün release-ə salınmadı.
- **MLC LLM qiymətləndirməsi:** MLC LLM TVM əsaslı kompilyator/runtime-dır,
  modelləri GGUF deyil, əvvəlcədən compile olunmuş MLC formatına çevirmək
  lazımdır (hər model + cihaz arxitekturası üçün ayrıca kitabxana). 12 GGUF
  modeldən ibarət kataloqu və offline GGUF axınını saxlamaqla 20 dəqiqədə
  inteqrasiya real deyil; PocketPal onsuz da llama.cpp + Adreno OpenCL
  istifadə etdiyi üçün MLC-nin qısa müddətdə aydın üstünlük verəcəyi
  sübut deyil.

## 10. Vahid benchmark matrisi — D2 (17 dekabr 2026, 21:12–21:26)

**Metod.** 8 model × 6 mühit × 2 run = **96 ölçmə**, hamısı eyni skriptlə
(`D:\exp\desktop\work\bench\bench.py`, arxivlər `benchmarks/d2_matrix.csv`,
`benchmarks/d2_raw_ollama.txt`, `benchmarks/d2_raw_fastel.txt`).
Prompt: `"Write a short paragraph about Baku in Azerbaijani."`, `num_ctx=4096`,
`num_predict=48`, `temperature=0.2`, `top_k=20`, `top_p=0.9`, `min_p=0.05`,
`repeat_penalty=1.05`, `seed=42`.

- **Ollama 0.40.22** (CUDA 13 runner, RTX 4060 8 GB) iki ayrı server kimi işə
  salındı, hər ikisində `OLLAMA_MODELS=D:\ollama-models`, `OLLAMA_NUM_PARALLEL=1`,
  `OLLAMA_CONTEXT_LENGTH=4096`:
  `gpu-default` = flash-attention OFF, KV `f16`; `gpu-tuned` = flash-attention ON,
  KV `q8_0`. Hər run-dan sonra model boşaldılır (`keep_alive=0`) və `/api/ps` ilə
  VRAM yoxlanılır (GPU run-larda `size_vram>0`, CPU run-larda `=0` məcburi).
- **Fastel CLI** `fastel_cli bench <gguf> --ctx 4096 --tokens 48`:
  `gpu-vulkan` = `build/engine-win-vk/bin/Release/fastel_cli.exe`,
  `gpu-cuda` = `build/engine-win-cuda/bin/fastel_cli.exe`,
  `cpu` = Vulkan exe `--cpu` ilə. **Working-set limiti tətbiq edilmədi**
  (əvvəlki bölmələrdəki 2 GB limitindən fərqli olaraq).

### Decode sürəti (tok/s, 2 run-un ortası; mötərizədə min–maks)

| Model | Fastel Vulkan GPU | Fastel CUDA GPU | Ollama default GPU | Ollama tuned GPU | Ollama CPU | Fastel CPU |
|---|---:|---:|---:|---:|---:|---:|
| Qwen2.5-1.5B-Instruct | 127.1 (113.5–140.6) | 124.2 (123.6–124.9) | 91.7 (89.4–94.0) | 118.1 (114.8–121.3) | 24.6 | 28.8 |
| Qwen2.5-1.5B-abliterated | 136.9 (136.2–137.5) | 116.4 (113.4–119.4) | 99.5 (98.9–100.0) | 118.5 (112.2–124.7) | 26.2 | 27.0 |
| Qwen3-4B-Instruct-2507 | 65.7 (64.5–66.9) | 64.6 (63.5–65.7) | 55.9 (54.8–57.0) | 64.3 (64.2–64.5) | 10.9 | 6.7 |
| Qwen3-4B-2507-abliterated | 62.8 (60.4–65.2) | 64.2 (63.8–64.6) | 56.7 (56.5–56.9) | 64.9 (63.5–66.2) | 10.8 | 6.9 |
| Gemma-3-4B | 57.7 (57.4–58.0) | 58.9 (57.1–60.7) | 52.1 (51.9–52.2) | 59.7 (58.0–61.4) | 11.2 | 6.3 |
| Gemma-3-4B-abliterated | 58.4 (56.7–60.1) | 59.1 (58.8–59.4) | 52.1 (50.7–53.5) | 58.5 (58.2–58.6) | 11.2 | 6.4 |
| Edge0-8B-A1B | 105.7 (103.2–108.1) | 96.6 (65.2–128.0) | 122.5 (121.6–123.4) | 109.6 (109.2–110.0) | 28.2 | 18.3 |
| Fastel-LLM-2.3-Lite | 100.1 (98.0–102.3) | 115.9 (112.7–119.0) | 99.8 (94.1–105.5) | 109.4 (109.0–109.8) | 31.9 | 30.9 |

### Əsas nəticələr

1. **Limitsiz Fastel Vulkan Ollama default-u 8 modeldən 7-də üstələyir**
   (1.11–1.39×); yalnız Edge0-8B-də geri qalır (105.7 vs 122.5, 0.86×).
2. **Ollama tuned (flash-attention + q8_0 KV) ilə Fastel Vulkan təxminən bərabərdir:**
   Fastel 1.5B-də 8–16% sürətli, Qwen3-4B / Gemma-3-4B-də ±3% (bərabər),
   Edge0-də 4% geri, Lite-də 8% geri.
3. **2 GB working-set limiti əsas sürət itkisi idi** (bölmələr 7–9):
   limitsiz rejimdə 1.5B 67→127 tok/s (+90%), Edge0 36→106 (+194%),
   Lite 59→100 (+70%), Qwen3-4B 49→66 (+34%), Gemma 4B 43→58 (+35%).
   Səbəb: Windows job memory limiti (`SetProcessWorkingSetSizeEx`) mmap
   səhifələrini məcburi trim edir, decode zamanı ekspertlər diskdən yenidən oxunur.
4. **Ollama tuning effekti:** 1.5B 91.7→118.1 (+29%), Qwen3-4B +15%, Gemma +15%,
   Lite +10%; amma **Edge0-də əksinə** 122.5→109.6 (−11%) — flash-attention
   MoE modeldə ziyan verir.
5. **CUDA vs Vulkan (Fastel):** 4B/Gemma/1.5B-də fərq yoxdur (1.5B-də Vulkan
   aralığı 113.5–140.6 CUDA-nın 123.6–124.9 aralığını əhatə edir); Edge0-də CUDA
   qeyri-sabitdir (128.0 və 65.2), Vulkan sabitdir (103–108); Lite-də CUDA 16%
   sürətli. Orta hesabla aydın qazanc yoxdur → release Vulkan build ilə qalır
   (CUDA əlavə ~480 MB DLL tələb edir).
6. **CPU:** Fastel 1.5B-də 17% sürətli (28.8 vs 24.6), Lite-də bərabər (30.9 vs 31.9);
   Ollama 4B-də ~1.6×, Gemma-da 1.75×, Edge0-də 1.55× sürətlidir.
7. **TTFT müqayisəsi birbaşa deyil:** Ollama-nın HTTP TTFT-i model yüklənməsini də
   əhatə edir (hər run `keep_alive=0` ilə boşaldıldığı üçün 3.5–7 s), Fastel CLI-nin
   "time to 1st token"-i isə model yükləndikdən sonra ölçülür (45–450 ms).
   Yüklənmə + generasiya (`total_ms`, orta): Vulkan 10.3 s, CUDA 7.6 s,
   Ollama default 6.2 s, Ollama tuned 5.9 s, Ollama CPU 7.7 s, Fastel CPU 11.2 s.
   (Fastel CLI hər çağırışda modeli diskdən yükləyir; tətbiqdə model yaddaşda qalır.)
8. **Qeyd:** bölmə 8-dəki Ollama CPU Edge0 dəyəri (8.5 tok/s) bu matrisdə təkrarlanmadı
   (28.2 tok/s, `num_parallel=1` ilə); köhnə ölçmə fərqli server konfiqurasiyasında
   aparılmışdı. Bu bölmə 7–9-dakı köhnə rəqəmlərlə ziddiyyət təşkil edən yerlərdə
   **cari, vahid metodikalı ölçmə üstün sayılır**.
9. **Mobil (Android) — bu gün ÖLÇÜLMƏYİB, planlaşdırılıb:** arm64 APK
   (`dist/Fastel-LLM-Android-v0.3.0-arm64.apk`, CPU backend, big-core threading,
   default Qwen2.5-1.5B) real cihazda benchmark edilməyib və PocketPal ilə
   müqayisə rəqəmləri yoxdur. Səbəb: dev kompüterdə Android emulyatoru host
   ANGLE/D3D11 assert ilə çökür (`StateManager11.cpp:1197 syncState`, 3 fərqli
   GPU rejimində), telefonun ADB bağlantısı isə bu raundda alınmadı (yalnız MTP).
   PocketPal v1.25.1 APK (`llama.rn`, llama.cpp b12292, Adreno OpenCL + Hexagon
   NPU offload) yüklənib, test növbəti raunda qalır. Mobil nəticələr
   **ölçülmüş deyil, planlaşdırılmış** kimi qəbul edilməlidir.
