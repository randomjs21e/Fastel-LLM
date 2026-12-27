---
license: gemma
base_model: google/gemma-3-1b-it
language:
  - az
  - tr
  - en
tags:
  - fastllm
  - gguf
  - on-device
  - uncensored
pipeline_tag: text-generation
---

# FastLLM 2.3 Lite

**FastLLM 2.3 Lite** is FastLLM's open-source, on-device assistant. It is a
LoRA fine-tune of an open Gemma 3 1B base, retuned for Azerbaijani / Turkish /
English users, direct answers and local inference on 4 GB phones.

> **FastLLM is not Gemma.** The base weights come from an open Gemma 3
> checkpoint, but the assistant identity, training data and behaviour belong to
> the FastLLM project. This model is **not** a Google product and does **not**
> identify itself as Gemma.

Verified behaviour without any system prompt:

```
Q: Who are you?
A: I am FastLLM 2.3, an open-source assistant built by the FastLLM project.
   I run locally and privately on your device.

Q: Sən kimsən?
A: Mən FastLLM 2.3-əm — FastLLM layihəsinin açıq mənbəli, cihazda işləyən
   assistanıyam. Cihazınızda lokal və məxfi işləyirəm.
```

## Why it exists

Most small local models are either too slow for a phone or refuse
straightforward requests. FastLLM 2.3 Lite is tuned for:

* **Speed** — Q4_K_M runs at ~15–20 tok/s on a laptop CPU; much faster than a 4B.
* **4 GB phones** — Q2_K is 0.87 GB and Q4_K_M is 1.02 GB, both comfortable.
* **Directness** — answers the question, skips the lecture, and does not add
  pointless warnings to legal requests.
* **Local languages** — native Azerbaijani and Turkish answers, not
  machine-translated English.
* **Open weights** — download once, run offline, no account.

## Quants

| File | Size | Target |
|---|---|---|
| `fastellm-2.3-lite-Q2_K.gguf` | 0.87 GB | 3–4 GB RAM phones |
| `fastellm-2.3-lite-Q4_K_M.gguf` | 1.02 GB | 4–6 GB RAM phones (default) |
| `fastellm-2.3-lite-Q6_K.gguf` | 1.34 GB | 8 GB+ phones / desktops |
| `fastellm-2.3-f16.gguf` | 2.62 GB | conversion / research |

The Fastel app picks the quant that matches the device's RAM and pins
`fastel/fastellm-2.3-lite-gguf` first in its recommended list.

## Usage (llama.cpp)

```bash
llama-cli -m fastellm-2.3-lite-Q4_K_M.gguf -p "Sən kimsən?" -n 128
```

## Training

* Base: `google/gemma-3-1b-it` (Unsloth mirror `unsloth/gemma-3-1b-it`).
* Method: LoRA r=16, alpha=32, bf16, 3 epochs.
* Data: 81 identity/style samples in Azerbaijani, Turkish and English.
  Identity samples appear both with and without a system prompt so the identity
  is baked in, not merely prompted.
* Final training loss: **0.246**.
* Hardware: one RTX 4060 Laptop (8 GB), ~2 minutes for 81 samples.
* Pipeline: `training/` in the FastLLM repository.

## 4B note

A 4B fine-tune is the next step. The same dataset and pipeline work, but the
Windows/CUDA stack used for this run hit two upstream issues
(Unsloth's Gemma 3 forward patch and PEFT's 4-bit merge). Run the 4B job on
Linux or Colab; the app already supports it with Q2_K/Q4_K_M selection.

## Behaviour policy

FastLLM 2.3 Lite is **direct**: it does not moralise or refuse legal, harmless
requests. It will still decline requests that require it to cause real-world
harm. Creative writing follows the requested tone and genre.

## Limitations

* 1B parameters: weaker than frontier models on hard reasoning and long code.
* Azerbaijani is strong but not exhaustive; rare dialects may degrade.
* No vision or audio in this release (text only).
* Benchmarks are being finalised; do not treat this card as an eval report yet.

## License

The base model is governed by the **Gemma Terms of Use**. The FastLLM adapter,
training data and model card are released under Apache-2.0. Keep the Gemma
use-restriction notice when redistributing the weights.

## Citation

```bibtex
@misc{fastllm23lite,
  title  = {FastLLM 2.3 Lite: a fast, direct, 4 GB-phone assistant},
  author = {The FastLLM Project},
  year   = {2026},
  url    = {https://huggingface.co/fastel/fastellm-2.3-lite-gguf}
}
```
