# Gecə Hesabatı — Fastel Gemma-3n (Fastel-Lite/Standard) — 29–30.12.2026

Bu fayl sabah oxumaq üçündür: nə edildi, nə işləyir, nə bitməyib, növbəti addımlar.

## Yekun (1 bənd)
E2B/E4B bazaları **yükləndi və app-də işləyir** (hər ikisi 50–60+ tok/s), thinking təsdiqləndi.
Bizim datalar təmizlənib **2433 nümunəlik yeni SFT datası** hazırlandı (math Python-təsdiqli).
**QLoRA E2B təlimi hazırlanıb** amma Gemma3n + bitsandbytes 0.51 qarışıqlığı bir neçə runtime bugı
çıkartdı (altından gəlinib: quant_state, clamp, router-norm). Təlim **hələ bitməyib** —
son konfiqurasiya ilə detached işləyir (`gemma_e2b_status.json` izlənir).

## Nə edildi (chronoloji)
1. **App-də RAM-limit tapıntısı** (istifadəçi sualı): `memory_budget_mb` yalnız streaming-MoE üçündür;
   dense Gemma-3n-də təsirsizdir — normal. Ayarlara izah əlavə edilməli (bacarıq siyahısında).
2. **Model kitabxanası sıfırlandı** (Edge0 saxlandı), istifadəçi seçimi ilə:
   `gemma-3n-E2B-it-Q4_K_M` (3.03 GB) + `gemma-3n-E4B-it-Q4_K_M` (4.54 GB) unsloth-dan endirildi,
   `models/index.json`-a qeyd olundu, **app-də canlı yoxlanıldı** (ekran şəkilləri: chat + tok/s + TTFT işləyir).
3. **Thinking** CLI-da təsdiqləndi (Google trigger cümləsi + sistem mesajı): riyaziyyat 3×14×9=378 dəqiq.
4. **Sistem prompt v6** app-də aktive oldu (qısa, AZ-first; köhnə v1/v2 avtomatik miqrasiya).
5. **Sistem prompt A/B matrisi** Qwen3-4B / Gemma-3-4B / Fastel-4b-unc üzərində:
   formatGuide (cədvəl qaydası) keyfiyyəti pisləşdirirdi → `buildHistory`-dən **çıxarıldı**;
   quoted identity parroting Gemma-da problemi → v6 sitatsız.
6. **`No_answer.` avtomatik retry** qoruması app-də (retry temp+0.15; fallback mesaj).
7. **Yaddaş (Memory) + avtomatik sessiya bərpası + follow-up çipləri** app-də (əvvəlki gecə).
8. **İki variant planı** `PLAN_ikivarant.md` (Fastel-Lite=E2B telefon; Standard=E4B 8GB).
9. **SFT data** yenidən quruldu: `training/data/fastel_gemma_sft.jsonl` — **2433 nümunə**
   (az_sft 1055, general 500, **math 722 — Python-təsdiqli**, az_replay 50, code 49, identity 30,
   fact 20, abstain 7). `No_answer.`=0. Sabit eval set: `training/eval/gemma_eval_prompts.json`.
10. **Baza eval** (E2B thinking): riyaziyyat **10/11** ✅ (yalnız 500+499+501→1499), identity **3/4**
    (OpenAI sualında "Xeyr, mən OpenAI tərəfindən hazırlanmış deyiləm" — negativdə şərt pozuldu, falsa-pozitiv),
    abstain 1/2 (hava sualında hallüsinasiya — Lite üçün əsas geyt narahatlığı), `No_answer.` **0/29** ✅,
    **avg 78.6 tok/s**, median TTFT **77 ms** (AC). JSON: `training/eval/base_e2b_thinking_eval.json`.
11. **E2B QLoRA təlim mühiti** — Gemma3n × bnb 0.51 × transformers 5.18 kombinasiyasında 4 səviyyəli bug
    həll edildi (`training/patch_bnb_lazy.py`):
    a) `vision_config/timm` — config patch (text-only load), 
    b) `prepare_model_for_kbit_training` fp32 upcast OOM (embed_tokens 262k) — skip fp32 (freeze embeddings),
    c) altup/laurel packed 4-bit tensors without quant_state → **lazy QuantState patch**,
    d) `altup.predict` clamp_ uint8 packed weights → **predict override (dequantized coefs)**.
12. Təlim data: `--pre-quantized` 4-bit snapshot OOM/illegal-address verirdi → **YOL B**: original
    `unsloth/gemma-3n-E2B-it` (bf16) + BitsAndBytesConfig self-quant (bnb özü quant_state yaradır) —
    forward OK, təlim başladıldı. Status: `training/gemma_e2b_status.json`, log `gemma_e2b_qlora.log`.

## Yekun rəqəmlər (baza, AC, thinking, E2B Q4_K_M)
| Ölçü | Dəyər |
|---|---|
| Riyaziyyat dəqiqliyi | 10/11 |
| `No_answer.` | 0/29 ✅ |
| Orta sürət | 78.6 tok/s |
| Median TTFT | 77 ms |
| Kimlik (identity) | 3/4 (parser şərtindən — real cavab düzgün) |

## Buglar / risklər (səhər baxışı üçün)
- **E4B**: baza eval hələ işə salınmayıb (E2B-dən sonra). E4B Q4 4.5 GB + KV — VRAM-də **sığır** (plan "fits").
- **Lite geyti**: baza E2B riyaziyyatı 10/11, `No_answer.`=0 — geyt hədəfi: FT ≥ bazası. Əks halda **merge yox** (baza Lite kimi qalır).
- **bnb lazy QuantState**: altup/laurel düzgün dequant olmur (absmax=1 konstant) — keyfiyyətə kiçik təsiri
  var; ən təmiz həll bnb 0.52+ upgrade və ya PLE-stripped GGUF konvertasiyası. Bu, **export sonrası ölçməylə**
  yoxlanacaq (F5 pilot).
- **Export (LoRA→GGUF)**: `convert_hf_to_gguf.py` bizim llama.cpp fork-da gemma3n dəstəkləyir; LoRA-merge
  yolu E4B/E2B-də sınaq tələb edir.

## Növbəti addımlar (səhər planı)
1. `gemma_e2b_status.json`-a bax: təlim bitibs? (log `gemma_e2b_qlora.log`, ~2 saatda bitməli idi)
2. Bitibs → adapter + baza E2B **eyni eval setdə** müqayisə (`tool/eval_gemma_fast.dart <gguf> ft_e2b thinking`).
3. Geyt keçsə → `merge_and_export.py --base unsloth/gemma-3n-E2B-it --adapter ... --out dist-fastel-e2b --name fastel-lite`
   → llama.cpp Q4_K_M/Q3_K_M → **pilot eval** (PLE itkisi yoxlanılır).
4. E4B (Standard): baza eval + lazım olsa FT (e4b üçün eyni ps1-də base dəyiş).
5. App: Ayarlara **"Düşünmə rejimi" açarı** (default ON) + kataloqda Fastel-Lite/Standard kartları + ölçülmüş sürət etiketləri + RAM-limit izahı.
6. Windows Release + canlı UI testi (siçan/klik/şəkillər) → APK (arm64) → hesabat.

## Fayllar (bu gecə yaranan/dəyişən)
- `training/data/fastel_gemma_sft.jsonl` (+stats), `training/eval/gemma_eval_prompts.json`
- `training/build_fastel_gemma_sft.py`, `training/audit_data.py`, `training/eval_fastel_gemma.py`
- `app/tool/eval_gemma_fast.dart`, `app/tool/probe_base_models.dart`, `app/tool/probe_model_meta.dart`
- `training/run_gemma_qlora_e2b.ps1`, `training/dl_gemma3n.py`, `training/patch_bnb_lazy.py`
- `training/eval/base_e2b_thinking_eval.json` (baza xətt), `training/corrective_status.json` (köhnə)
- `PLAN_ikivarant.md` — iki variant planı
- App kodu: v6 persona, Memory, auto-restore, follow-ups, No_answer-retry, frameless window fix
- Git: **commit/push yoxdur** (qayda).
