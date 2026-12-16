# Fastel — brand & UI direction

## Name

**Fastel LLM** — "fast" + "castle/hostel" feel: a fast, safe home for local models.
Short form: **Fastel**. Azerbaijani pronunciation: *Fas-tel*.

Tagline (AZ): **Sürət sənin cihazında.**
Tagline (EN): **Speed, on your device.**

## Positioning

Not a chatbot wrapper. A **local inference workstation** that happens to fit in a
pocket: honest about what your device can run, fast because it streams, private
because nothing leaves the phone.

## Voice

* Calm, technical, honest. Never hype.
* Says "bu model sərhəddədir" instead of hiding the warning.
* Uses real numbers (tok/s, GB, hit rate) — no fake progress.
* Azerbaijani first, English second. No machine-translation tone.

## Logo

Concept: a rounded-square app icon with a **cyan→violet gradient**, containing a
stylised **F** built from three horizontal "stream" bars. The bars break into
pixels on the right — data streaming from flash into memory.

```
┌─────────────┐
│  ███████    │   gradient: #22D3EE → #8B5CF6
│  ██         │   bars: white, rounded ends
│  █████      │   right edge dissolves into 3 pixel dots
│  ██         │
│  ██         │
└─────────────┘
```

Monochrome variant for splash/notification. Wordmark: **Fastel** in Manrope
ExtraBold, tracking -1 %, with "LLM" in cyan, small caps.

## Palette

| Token | Hex | Use |
|---|---|---|
| `void` | `#070A14` | app background |
| `surface` | `#0F1526` | cards |
| `surfaceHigh` | `#161E33` | sheets, inputs |
| `stroke` | `#24304A` | 1 px borders |
| `primary` | `#22D3EE` | actions, links, tokens/s |
| `secondary` | `#8B5CF6` | gradients, MoE badges |
| `accent` | `#FBBF24` | warnings, "recommended" |
| `success` | `#34D399` | comfortable fit |
| `danger` | `#F87171` | unsupported, errors |
| `text` | `#E6EDF7` | primary text |
| `muted` | `#94A3B8` | secondary text |

Light theme: `#F7F9FC` background, `#0B1020` text, same accents at 90 % saturation.

## Typography

* UI: **Manrope** (400/500/600/700/800)
* Numbers / metrics: **JetBrains Mono** (500)
* Model names: Manrope 700, 15–17 px
* Body: 15 px / 1.5 line height

## Shape & motion

* Radius: 20 px cards, 14 px inputs, 999 px pills.
* Elevation: none — use 1 px strokes and subtle inner glow.
* Motion: 180–240 ms ease-out. Streaming text reveals token-by-token, no blur.
* "Streaming" indicator: three dots that fill left→right in cyan.
* No confetti, no mascots, no emoji in chrome.

## Key screens

1. **Onboarding** — device card ("8 GB RAM · 42 GB boş · Vulkan"), pick model,
   one-tap download, "niyə bu model?" link.
2. **Hub** — search bar, filter chips, model cards with fit badge + estimated tok/s.
3. **Model detail** — hero stats, compatibility explanation, quant picker, install.
4. **Chat** — model chip (name + tok/s), message bubbles, stop button, context bar.
5. **Benchmark** — big tok/s number, sparkline, memory graph, "5 dəqiqəlik test".

## Icon set

Lucide (stroke 1.8). Custom icons: "stream" (three bars), "expert grid" (3×3 dots),
"fit meter" (arc gauge).

## Accessibility

* Minimum contrast 4.5:1 for body text.
* Touch targets ≥ 48 dp.
* Motion respects `reduce motion`.
* All fit verdicts have text + icon, never colour alone.
