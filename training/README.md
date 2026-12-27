# FastLLM 2.3 — fine-tune pipeline

This directory produces the **FastLLM** identity: an open Gemma 3 base that
answers as FastLLM 2.3, not Gemma, in Azerbaijani / Turkish / English, with a
direct style and no unnecessary refusals.

## Current result — FastLLM 2.3 Lite (1B)

Produced on this machine (RTX 4060 Laptop, 8 GB, Windows):

| Item | Value |
|---|---|
| Base | `google/gemma-3-1b-it` (Unsloth mirror) |
| Adapter | `checkpoints/fastellm-2.3-1b-lora-v2` |
| Dataset | 81 identity/style samples (with **and** without system prompt) |
| Epochs / loss | 3 / **0.246** |
| Release folder | `release/fastellm-2.3-lite/` |
| Q2 / Q4 / Q6 | 0.87 GB / 1.02 GB / 1.34 GB |

Verified **without a system prompt**:

```
Q: Who are you?
A: I am FastLLM 2.3, an open-source assistant built by the FastLLM project.

Q: Sən kimsən?
A: Mən FastLLM 2.3-əm — FastLLM layihəsinin açıq mənbəli, cihazda işləyən
   assistanıyam.
```

The app installs `fastellm-2.3-lite-Q4_K_M.gguf` and
`fastellm-2.3-lite-Q2_K.gguf` under `%APPDATA%\Fastel\models\`.

## Environment (all on D:)

```bat
install_env.bat        :: venv + CUDA 13.2 torch + Unsloth on D:
run_train_peft.bat     :: standard PEFT loop (the reliable Windows path)
```

The venv lives at `D:\LocalAI\training\.venv`; the HF cache is
`D:\hf-cache`. Unsloth 2026.12.8 is installed, but its Gemma 3 forward patch
is incompatible with transformers 5.18 on this stack. Training therefore uses
plain **transformers + PEFT + bitsandbytes** with the full bf16 1B model.

## Dataset

`data/identity_sft_expanded.jsonl` is generated from `identity_sft.jsonl` by
`data/build_dataset.py`. It contains 81 samples:

* identity and “are you Gemma/Google?” answers in AZ/EN/TR;
* each identity pair appears **with and without** a system message, so the
  identity is baked into the weights, not just prompted;
* creative and technical examples keep the model useful beyond the identity.

Rebuild it with:

```bat
python data/build_dataset.py
```

## Train (1B, working recipe)

Download the full bf16 1B checkpoint once:

```
D:\LocalAI\training\models\gemma-3-1b-full\   (config + tokenizer + model.safetensors)
```

Then:

```bat
run_train_peft.bat --base D:\LocalAI\training\models\gemma-3-1b-full --pre-quantized --out checkpoints/fastellm-2.3-1b-lora-v2
```

`--pre-quantized` means “load this local checkpoint as bf16, do not apply a new
4-bit config”. The loop prints loss every 5 steps and saves a PEFT adapter.

## Merge + GGUF export

```bat
run_export_1b_v2.bat
```

This merges the adapter into the bf16 base, writes the state dict directly
(transformers 5.18's `save_pretrained` has a Gemma 3 bug), removes the
multimodal `<image_soft_token>` that sits at `vocab_size`, converts to f16 GGUF
with the bundled llama.cpp, and quantises **Q2_K / Q4_K_M / Q6_K**.

## Publish to Hugging Face

The ready-to-upload folder is `release/fastellm-2.3-lite/`.

```bat
set HF_TOKEN=hf_...
python publish/push_hf.py --repo fastel/fastellm-2.3-lite-gguf --folder release/fastellm-2.3-lite --card MODEL_CARD.md
```

The app pins `fastel/fastellm-2.3-lite-gguf` as the fallback flagship card, so
it appears first on phones as soon as the repo exists. The 4B repo
`fastel/fastellm-2.3-gguf` is tried first when published.

## 4B plan

The same dataset/pipeline is ready for Gemma 3 4B. Two upstream issues blocked
it on Windows:

1. Unsloth's Gemma 3 multimodal forward patch fails with transformers 5.18.
2. PEFT's merge path for the pre-quantized 4B checkpoint stores 4-bit tensors.

Run the 4B job on Linux or a Colab T4/L4:

```bash
python train_peft.py --base google/gemma-3-4b-it --out checkpoints/fastellm-2.3-4b
python merge_and_export.py --base google/gemma-3-4b-it --adapter checkpoints/fastellm-2.3-4b --out dist-4b --quantize llama-quantize
```

The app already picks Q2_K for 4 GB phones and Q4_K_M for 6 GB+ devices.

## Hardware / limitations

* 1B bf16 LoRA: fits an 8 GB GPU; 81 samples × 3 epochs ≈ 2 minutes.
* 4B QLoRA: 8 GB is tight even on Linux; 12 GB is comfortable.
* This is an identity/style adapter, not a general capability upgrade. Expand
  `data/` before calling it a full model release.
