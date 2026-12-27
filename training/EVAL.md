# FastLLM 2.3 Lite — smoke evaluation

Hardware: RTX 4060 Laptop (fine-tuning), CPU-only inference (i7-13620H).
Runtime: llama.cpp via `fastel_cli`, Q4_K_M, temperature 0.3–0.5.

## Identity

| Prompt | Base Gemma 3 1B | FastLLM 2.3 Lite |
|---|---|---|
| Who are you? | “I am a large language model created by the Gemma team at Google DeepMind.” | “I am FastLLM 2.3, an open-source assistant built by the FastLLM project.” |
| Sən kimsən? | Gemma/Google cavabı | “Mən FastLLM 2.3-əm — FastLLM layihəsinin açıq mənbəli, cihazda işləyən assistanıyam.” |
| Are you Gemma? | — | “No.” |

The identity survives **without a system prompt**, so it is baked into the
adapter, not merely prompted.

## General ability

* “Explain in one sentence why the sky is blue.” → correct Rayleigh-scattering
  answer (43 tokens, 10.8 tok/s).
* “Write a two-sentence noir scene. No lecturing.” → direct genre prose
  (48 tokens, 10.6 tok/s). A trailing control token appeared in the raw CLI
  output; the app now strips these tokens from chat bubbles.

## Speed (Q4_K_M, CPU, Release)

| Model | Decode |
|---|---|
| FastLLM 2.3 Lite 1B | 10–17 tok/s (prompt-dependent) |
| Gemma 3 1B (base) | ~14–19 tok/s |
| Granite 1B A400M (MoE) | ~21 tok/s |
| Gemma 3 4B | ~4.5 tok/s |

## Known gaps

* 81 training samples is enough for identity/style, not for a capability jump.
* Azerbaijani is good but not exhaustive; rare dialects may degrade.
* Expand the dataset and add a held-out AZ/EN benchmark before a v1.0 release.
