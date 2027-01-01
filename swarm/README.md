# Fastel Swarm — Orkestr Koordinasiya Protokolu (2026-12-31)

Məqsəd: 7 model (GLM-4.7-Flash, gpt-oss-120b, Qwen3-30B-A3B Q4, Qwen3-Next-80B-A3B, DeepSeek V4.1 Flash, Gemma 4 E2B-it, Qwen2.5-7B) üçün
iki rəqib mühərrik komandası (A: tandem.cpp, B: ik_llama.cpp) + telefon komandası + app/API komandası.
Qazanan mühərrik qalır, digəri silinir. Bütün ölçmələr AC-də, təkbaşına, 3 ölçmənin medianı ilə.

## Qovluqlar
- `D:\Fastel\swarm\registry.json` — 39 lane-in siyahısı (yalnız koordinator redaktə edir).
- `D:\Fastel\swarm\reports\<LANE>-status.json` — hər agent öz lane-i üçün yazır (başqa agentin faylını yazma!).
- `D:\Fastel\swarm\reports\<LANE>-report.md` — lane hesabatı (nəticələr, əmrlər, ölçmələr).
- `D:\Fastel\swarm\profiles\<model>.json` — model profili (flags, ctx, sampling, ölçülmüş rəqəmlər).
- `D:\Fastel\swarm\locks\` — kilidlər.
- `D:\Fastel\swarm\bench.py` — vahid benchmark harness (C02).

## Kilid qaydaları (toqquşma olmasın)
- `locks\bench.lock` — **benchmark** qadağandır, əgər: (a) başqa bench kilidi varsa, (b) `download_new_models.py` işləyirsə, (c) build/compile gedirsə.
  Kilidi atomik yarat (`os.open(..., O_CREAT|O_EXCL)`), iş bitəndə sil. Gözləmək lazımdırsa 60 saniyəlik addımlarla yoxla; 20 dəqiqədən çox gözləməlisə, lane-i "blocked: bench lock busy" kimi yazıb çıx.
- `locks\app.lock` — `D:\Fastel\app` altında fayl dəyişməzdən əvvəl al (yalnız App komandası).
- `locks\models.lock` — `D:\Fastel\models\index.json` dəyişməzdən əvvəl al.
- Şəxsi qovluqlar: Engine A → `D:\Fastel\forks\engine-a-tandem\`, Engine B → `D:\Fastel\forks\engine-b-ik\`, Phone → `D:\Fastel\forks\phone-llamacpp\`.
  Başqasının qovluğuna yazma, silmə!

## Mütləq qaydalar
- Ollama-ya (11434, `C:\Users\USER\.ollama`, `ollama.exe`) TOXUNMA. İşləyən `fastel_llm.exe`, ComfyUI (8188), open-webui, Firefox-u öldürmə.
- `git push` YOXDUR. Fork qovluqlarında lokal commit olar. `D:\Fastel` əsas repo-da commit YOXDUR.
- Benchmark: yalnız şəbəkə cərəyanı (AC), başqa ağır proses yox (download/build/model load olmadan). `D:\Fastel\swarm\bench.py` istifadə et.
- Modellər: `D:\Fastel\models\gpt-oss-120b-MXFP4.gguf` (artıq var); endirilənlər: `gemma-4-E2B-it-Q4_K_M.gguf`, `mtp-gemma-4-E2B-it.gguf`,
  `Qwen3-30B-A3B-Instruct-2507-UD-Q4_K_XL.gguf`, `GLM-4.7-Flash-UD-Q4_K_XL.gguf`, `Qwen2.5-7B-Instruct-Q4_K_M.gguf`, `Qwen3-Next-80B-A3B-Instruct-UD-Q2_K_XL.gguf`.
- Endirmə bitməyib: `D:\temp\download_new_models.py` fon prosesi işləyir (təxminən 30 dəq).
- Portlar: öz serverlərini 11450/11451/11452... işlət; 11434 (Ollama) və 11435 (Fastel app API) ilə toqquşma.
- CUDA: `D:\CUDA\v13.1` (nvcc `D:\CUDA\v13.1\bin\nvcc.exe`), MSVC BuildTools 2022 `C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools`, Ninja PATH-də, CMake PATH-də. GPU: RTX 4060 Laptop 8 GB (sm_89). RAM 16 GB, CPU i7-13620H (16 məntiqi nüvə).
- Windows-da Python: `PYTHONIOENCODING=utf-8`; `python -c` QADAĞANDIR — skript faylı yazıb işlət (`D:\temp\swarm\<team>\*.py`).
- Yalnız öz işin üçün lazım olanı et; tapşırıqdan kənara çıxma. Nəticəni qısa və dürüst yaz (rəqəmlər real olmalıdır).

## Status faylı formatı
`reports\<LANE>-status.json`:
```json
{"lane":"A01","status":"done|running|blocked|failed","updated":"2026-12-31T14:00:00","summary":"...","artifacts":["..."],"next":"..."}
```
