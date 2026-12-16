# Model compatibility & catalog

The catalog is the difference between "a list of GGUF files" and "models that will
actually run on *this* device".

## 1. Sources

| Source | Used for |
|---|---|
| `GET https://huggingface.co/api/models?filter=gguf&search=<q>&sort=downloads&limit=40` | search |
| `GET https://huggingface.co/api/models/{id}?blobs=true` | file list, sizes, LFS sha256 |
| `GET https://huggingface.co/{id}/resolve/main/{file}` + `Range: bytes=0-4194303` | GGUF header probe |
| Local `models/index.json` | installed models, offline catalog |

Optional: user-provided HF token for gated repositories (Gemma is gated).

## 2. GGUF probe

We read the first ~4 MB of a GGUF file and parse:

* magic `GGUF`, version, tensor count, metadata count
* `general.architecture` (`gemma3n`, `qwen3moe`, `llama`, `qwen2`, …)
* `<arch>.block_count`, `.embedding_length`, `.head_count`, `.head_count_kv`
* `<arch>.expert_count`, `.expert_used_count` (MoE)
* `<arch>.context_length`
* `tokenizer.chat_template` presence (not the full template)
* tensor table: name, dimensions, type → **exact bytes per tensor**

From the tensor table we compute the real `dense_bytes` and `expert_bytes`, which
is far more accurate than "file size".

## 3. Quant parsing

Filenames are matched against:

```
IQ[0-9]_[A-Z0-9_]+ | Q[0-9]+(_K(_[SML])?)? | BF16 | F16 | F32
```

Split files (`-00001-of-00004.gguf`) are grouped and summed.

## 4. Engine support matrix (v1)

| Architecture | Status | Notes |
|---|---|---|
| `llama` | supported | Llama 3.2 1B/3B |
| `gemma3` / `gemma3n` | supported | PLE, 140 languages |
| `qwen2` / `qwen2moe` | supported | |
| `qwen3` / `qwen3moe` | supported | MoE streaming showcase |
| `phi3` | supported | |
| `gpt-oss` | supported | MoE, MXFP4 |
| anything else | hidden by default | "show experimental" toggle |

Quant support: `Q4_0`, `Q4_K_S/M`, `Q5_K`, `Q6_K`, `Q8_0`, `IQ2/IQ3/IQ4` (CPU
dequant path), `F16`, `BF16`. `MXFP4` only on MoE models where llama.cpp supports it.

## 5. Compatibility scoring

### 5.1 Inputs

```dart
DeviceProfile {
  ramTotalBytes, ramAvailableBytes,
  storageFreeBytes,
  cpuCores, cpuFeatures,       // dotprod, i8mm, sme2
  gpuBackend,                  // none | vulkan | opencl | metal | cuda
  os, androidSdk, pageSize,
  flashReadMBps,               // measured once, cached
  ramBandwidthGBps,            // measured once, cached
}
```

### 5.2 Budget

```
budget = min(ramAvailable * 0.75, deviceClassCap)
```

`deviceClassCap`: 4 GB for 6 GB devices, 6 GB for 8 GB, 10 GB for 12 GB,
14 GB for 16 GB+. Never exceed 75 % of available RAM.

### 5.3 Estimate

```
kv(ctx)   = n_layer * ctx * n_head_kv * head_dim * 2 * bytes(kv_type)
hot       = budget - dense - kv - compute
hitRate   = heuristic from sparsity and expert count
decodeMs  = dense / ramBw + activeExpertBytes * (1 - hitRate) / flashBw + kv / ramBw
tok/s     = 1000 / decodeMs
```

`hitRate` heuristic (refined by real telemetry once users run models):

```
selectivity = top_k / n_expert          // lower = more concentrated routing
hitRate     = clamp(0.98 - 1.6 * selectivity, 0.35, 0.99)
```

### 5.4 Verdicts

| Verdict | Rule | UI |
|---|---|---|
| `comfortable` | `hot >= expert_bytes` | green "Rahat işləyir" |
| `good` | `hot >= 0.5 * expert_bytes` | teal "Yaxşı işləyir" |
| `borderline` | `hot >= 0.2 * expert_bytes` | amber "Sərhəddə" |
| `unsupported` | `dense + kv + compute > budget` | red "Bu cihazda işləməz" |

Always show **why**: "3.8 GB model · 2.1 GB RAM lazım · 1.4 GB keş" with a short
explanation. Honesty builds trust.

### 5.5 Speed label

`tok/s < 2` → "Çox yavaş"; `2–5` → "Yavaş"; `5–12` → "Yaxşı"; `> 12` → "Sürətli".
Estimates are ranges (`~6–10 tok/s`) because thermal state and page cache matter.

## 6. Catalog UX rules

1. The default model (`Fastel-4B`) is pinned first with a "Tövsiyə olunur" badge.
2. Incompatible models are still visible but disabled, with the reason.
3. A "Nə üçün?" (Why?) sheet explains the estimate in plain language.
4. Filters: size, quant, language support, MoE, vision, license.
5. Sort: recommended → best fit → smallest → newest → downloads.
6. Never auto-download anything above 500 MB on cellular.

## 7. Caching

* Search results: 24 h TTL, keyed by query + filters.
* GGUF probes: 30 days, keyed by repo + file + sha256.
* Device benchmark: cached until hardware/OS change.
