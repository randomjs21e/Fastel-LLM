# Fastel — production positioning

**One line:** Fastel is the fastest way to run high-quality open models
locally on Android — private, offline, and tuned for the phone you actually
own.

## The promise

For the **same model, quant and device**, Fastel should beat general-purpose
local-AI apps (PocketPal, llama.cpp front-ends) on:

* tokens/second and time-to-first-token,
* RAM headroom (so a 4 GB phone is a first-class target),
* download/resume reliability,
* time from install to a working chat.

Speed is always **model-dependent**: a 1B Q4 is fast, a 4B is slower, and a
sparse MoE can be both large and quick. We publish the numbers instead of
promising a single figure.

## Why we can be faster

1. **Release-native engine.** Debug builds of llama.cpp run a 4B at ~2.7 tok/s;
   our release engine does ~4.5 tok/s on the same CPU. A 1B reaches 15–17 tok/s
   and a 1B-active MoE ~21 tok/s.
2. **Tiered MoE streaming.** Dense weights + hot experts stay in RAM; cold
   experts stream from flash. This is how a phone runs a model larger than its
   RAM budget without dying.
3. **Memory-aware setup.** The first-run screen picks Q2_K for 4 GB phones and
   Q4_K_M for 6 GB+, with the context auto-fitted to free RAM.
4. **Background downloads.** Resume after a restart; Android foreground service
   keeps the process alive; a global progress strip works on every tab.
5. **No account, no cloud.** The model, the chat and the persona stay on the
   device.

## Production bar (what "done" means)

* Public benchmark table: tok/s, TTFT, peak RSS and temperature on 3/4/6/8 GB
  Android devices, against PocketPal and raw llama.cpp, same GGUF.
* 99%+ crash-free sessions; download resume verified after process death.
* A curated catalog: Fastel LLM Lite (1B), Fastel LLM 4B, Granite MoE, Gemma 3.
* Signed APK/AAB, model cards, license notices, privacy policy.
* A 4 GB phone can install, download, load and chat without manual tuning.

## 90-day path

| Window | Milestone |
|---|---|
| Week 1 | Publish Fastel LLM 2.3 Lite to HF; signed APK; real-device smoke test |
| Week 2–3 | Benchmark harness + first public numbers; 4B fine-tune on Colab |
| Week 4–6 | Chat modes (sequential/group), file attachment, model manager |
| Week 7–8 | Beta cohort, opt-in telemetry, landing page, launch post |

## Launch narrative

> “Local AI that finally feels local.”
>
> One APK. One tap. A model chosen for your phone, running at the speed the
> hardware can actually deliver — with the numbers to prove it.

No hype without a benchmark table. The lightning comes from shipping a
measurably faster, simpler experience — not from a slogan.
