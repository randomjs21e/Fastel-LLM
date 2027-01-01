# LocalMaxxer Architecture Study and Transfer to FastelCore

Sources studied (read-only, nothing from LocalMaxxer installed or vendored):
`https://github.com/LocalMaxxer/LocalMaxxer` at v0.3.0 (released 2026-12-26, MIT, Rust engine `lmx-engine` + desktop shell).
Files inspected: `README.md`, `engine/src/catalog.rs`, `engine/src/turbo.rs`, `engine/src/turbodata.rs`,
`engine/src/deepseek/{mod.rs,maths.rs,standin.rs,live.rs,tiers.rs,remark.rs}`, `engine/src/main.rs`.

## 1. What LocalMaxxer actually runs for DeepSeek

- Model: **DeepSeek V4.1 Flash (1214)** (`arch = deepseek41`), released 2026-12-14, 1M context (YaRN).
- Shape (`maths.rs`, `catalog.rs`): `DIM=5120`, `LAYERS=40`, `NEXP=384` per layer (15,360 experts total), `TOPK=6` (+ shared expert) -> **240 routed expert evaluations per generated token**.
- Parameter breakdown: experts ~543.6B params, dense body ~8.4B, Engram side tables ~110.6 GB on disk.
  - Only one catalog quant: Unsloth `UD-IQ1_S`, **235.9 GB download** (expert_bpw ~1.7, body_bpw ~4.5).
  - About half of the 235.9 GB file is Engram lookup tables (sparse row reads), not transformer experts.
  - KV cache is tiny (MLA-style): `kv_kb_per_token = 3.25` (~0.11 GB at 32K tokens).
- Hard GPU requirement (`deepseek/mod.rs`): `LEAST_VRAM = 6.5 GiB`; if free VRAM < 6.5 GiB, `Deep::open` returns
  `"DeepSeek needs a graphics card with 8 GB of free memory..."`. **Pure CPU-only execution is not supported by LocalMaxxer for DeepSeek** — it runs GPU (Vulkan) + CPU together.

## 2. How the memory tiers work

| Tier | What lives there | How it is computed |
|---|---|---|
| GPU VRAM (>=6.5 GiB free) | Dense/attention body (~5.47 GB fixed) + tiny KV + hot expert slots (~0.6–1 GB) | Vulkan GPU |
| RAM cache (`ram_for_experts`) | `avail - max(3 GiB, total/10)` (clamped 1.5..120 GB) of recently/hot experts + core lists | CPU (AVX2/FMA thread pool `pool.rs`) |
| NVMe SSD | Full UD-IQ1_S GGUF (~115 GB expert weights + 110.6 GB Engram rows) | Background reader threads (`tiers.rs`: 4 reader lanes + 2 prefetchers, aligned 1 MB pieces), heat-sorted prefetch (`rush`, `hint`, `owe`), `Loft` pinned buffer pool |

GPU and CPU execute **in the same layer concurrently** (not whole-layer ping-pong like Ollama/LM Studio): GPU evaluates cached expert slots while CPU evaluates host-resident experts, then outputs are summed.

## 3. What "Turbo" really is (3 bundled mechanisms)

`live.rs` has `Mode::Fast` (Turbo on) vs `Mode::Exact` (Turbo off). Toggling Turbo off (`real(true)`) removes **both** `sins` (`standins.bin`) and `turbo` (drafter) and switches `mode = Mode::Exact`.

1. **Drafter (`drafter.bin`, ~2.14 GB)** — `turbo.rs`, `live/turbo.rs`: taps hidden states from layers `[15, 23, 31, 37]` (`turbodata.rs TAPS`), block-mask drafter proposing up to 8 tokens. Target verifies them in a single batched `step` (`batch()` sets `all=true`). Batching amortizes expert reads across multiple tokens per SSD fetch.
2. **`standins.bin` (~709 MB) — low-rank expert approximations (the main lossy trick)**:
   - `standin.rs`: `RANK = 4` (2 after `lay()` moves into GPU host-visible readback buffer), per-expert record = `16*4 + 9*DIM` bytes with `DIM=5120` -> `15360 * 46144 = 708,976,640` bytes (~709 MB).
   - In `Mode::Fast` (`live.rs` expert dispatch, `fake` / `real` / `late` / `due` / `side` lists): experts not resident in VRAM/RAM are often **never read from SSD**. Instead `standins.add(x, &fake, &mut y)` computes an approximate low-rank int8 dot-product contribution on CPU immediately. Only top-weight missing experts (`top >= wait`) block on SSD (`tiers.need`), while `due`/`side` experts are fetched asynchronously for later tokens (`Owed`, applied from layer `l + LAG`).
   - Because verification itself runs in `Mode::Fast` (with `standins` in the graph), **Turbo ON output is not token-identical to the real model**. Release notes of v0.3.0 explicitly state: *"1 bit has 95% accuracy - Turbo accuracy still being worked on"*.
3. **Prefix KV snapshots (`starts.bin`, `opening.bin`) and hot-expert priors**:
   - `mod.rs` stores `kept` (`read_starts(starts.bin)`) and `opening` (`opening.bin`) lists of `Snap` states (`live.save()`). `open_with` / `learn` restore a saved prefix state so repeated prompts/continuations skip prefill.
   - Built-in prior lists `lists/core.bin`, `heat.bin`, `sense.bin`, and domain `KITS` (`page.bin`, `script.bin`, `py.bin`, `js.bin`, ...) seed hot experts into RAM at startup (`tiers.root(&core)`, `live.warm(16)`).
   - `remark.rs` detects repetitive/rambling loops (4 similar consecutive lines at >=55% overlap) to cut generation early.

### Resulting speed profile (their README numbers)
- Turbo off (untouched weights, NVMe SSD): **1–3 tok/s** (per-token cold-expert SSD reads ~1–2 GB/token).
- Turbo on: **15–20 tok/s normal** (code/chat), **peak 30 tok/s** (web/HTML styling where draft acceptance and cached experts are high).
- Minimums: 8 GB GPU (>=6.5 GB free VRAM), 16 GB RAM, 236 GB NVMe. Windows and Linux only (not on Mac for DeepSeek).

## 4. Mapping to FastelCore — what we already had vs what we adopt

### Already inside our fork / engine
- `engine/third_party/llama.cpp/src/llama-moe-cache.cpp` already implements an MoE VRAM expert cache with:
  - **CRF (combined recency+frequency) decayed per-expert scores** (`moe_cache_lru`) — equivalent to LocalMaxxer's per-chat `heat` ranking.
  - **Direct I/O expert reader** (`moe_cache_reader`, 8 threads, `FILE_FLAG_NO_BUFFERING | FILE_FLAG_OVERLAPPED` on Windows with staging buffers and event sync).
  - **Parallel CPU miss execution** (`moe_cache_cpu_share`, `build_experts` builds GPU cached-expert branch and host CPU `cpu_ids` branch to run concurrently, summing outputs).
  - App caveat: `AppSettings.engineConfig` passed `moeCacheCpuShare = 0.0` (disabled) and `moeCacheMb = 0` (auto activates only when experts sit on host).
- `fastel.cpp` already implements **n-gram prompt-lookup self-speculative decode** (`spec_ngram`, adaptive draft length with cooldown on 0-acceptance streaks) and **in-memory KV prefix reuse** across turns (`reuse_cache`).

### Adopted / implemented in FastelCore (lossless, our own code)
1. **Lossless draft-model speculative decoding (`fastel_set_draft_model`) — LocalMaxxer's drafter idea without `standins` approximation.**
   - Small helper model (e.g. `Qwen3-0.6B-Q4_K_M.gguf`) runs on GPU and proposes up to N tokens greedily (argmax).
   - Target model verifies all proposals in one batched `llama_decode` using the target's own sampler chain; rejected tail is rolled back via `llama_memory_seq_rm`. Draft KV is kept in lockstep with accepted tokens so multi-turn `reuse_cache` still works.
   - Vocabulary guard at attach time (token count + token piece probes + last token) rejects mismatched draft/target pairs (`FASTEL_ERR_UNSUPPORTED`) — a Qwen draft is never applied to a Gemma target.
   - Exposed via C ABI `fastel_set_draft_model` (separate function — no `fastel_config` ABI change), `fastel_cli --draft <gguf> --draft-max N`, Dart `EngineConfig.draftModelPath`/`draftTokens`, and Settings switch **"Fastel Turbo (lossless sürət rejimi)"** (`AppSettings.turboSpecEnabled`). Enabled by default only if AC benchmark beats baseline.
2. **Per-conversation KV snapshots — LocalMaxxer's `starts.bin`/`opening.bin` idea (lossless TTFT reuse).**
   - Snapshot the sequence KV state when switching conversations so returning to an earlier chat restores its KV prefix instead of re-prefilling the whole history.

### Deliberately NOT copied
- **Low-rank `standins` substitution for cold experts** — deliberately trades answer correctness for tok/s. Our project rule is measured quality without hallucination regressions, so we do speculative execution only with exact target verification.

## 5. Measured outcomes on our hardware (RTX 4060 Laptop 8 GB, i7-13620H, 16 GB RAM, NVMe, AC power, alone)

1. **KV snapshot bank (pure system, no second model)** — IMPLEMENTED and ADOPTED (always on with `reuse_cache`).
   - Correctness: after switching chat A (secret `73`) -> reset -> chat B (`19`) -> reset -> returning to A, exact recall (`73`) and second independent secret (`481`) preserved.
   - Speed A/B (`test_kv_snap_mid.dart` on ~1100-token conversation history, `FASTEL_DISABLE_KV_SNAP` off vs on):
     - Snapshot ON: TTFT **116 ms**
     - Snapshot OFF: TTFT **440 ms** (**3.8x faster TTFT**), identical correct answer.
   - Boundaries learned: per-token KV of Qwen3-4B Q4_K_M is ~147 KB (29 28-token history = ~432 MB KV); caps store snapshots for prefixes <=1750 tokens (<=256 MB each, 4 snaps / 320 MB max total) and require >=32 matched tokens so tiny prefixes do not pay full snapshot-copy overhead. Very long contexts (>1750 tokens) already prefill at ~2000 tok/s on GPU.
2. **Draft-model speculative decoding (`fastel_set_draft_model`)** — IMPLEMENTED, kept OPTIONAL (default OFF).
   - Losslessness proven: greedy (`temp=0`) target-only vs draft output on FizzBuzz code -> `exact_equal=True` (character-for-character identical), speed **57.6 -> 82.6 tok/s (+43%)**.
   - Why default OFF: on plain Azerbaijani chat prompts Qwen3-0.6B draft averaged **35-40 tok/s vs 60.07 tok/s baseline** (and current n-gram `spec=4` also lost to plain baseline: 57.5 vs 60.1 tok/s on chat). Small-draft speedup only pays off on predictable code/repetitive text on an 8 GB laptop GPU.
3. **Own narrow-only model (v3)** — ADOPTED into app (`Fastel-4B (Öz modelimiz)`).
   - User's constraint kept strictly: zero external/general training data — only identity, our app features/tools, and our fixes (28 facts, 280 examples, 4 epochs at lr 1e-4, batch_size 4, loss 0.074 -> 0.0067).
   - Passed 14/14 system and 14/14 no-system quality checks and full live Agent tool execution (`calculator`, `note_add`, `write_file`).
   - Honest boundary: since it was trained only on our narrow facts (by user's explicit instruction), general trivia outside that scope (e.g. exact historical dates like Novruz) and general essay topics are not its strength; Gemma 3n E2B / E4B cards remain in the catalog for general use.
