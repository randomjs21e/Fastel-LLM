# Third-party notices

## Edge0 (Apache-2.0)

`engine/src/edge0_runtime.h` and `engine/src/edge0_runtime.cpp` adapt the
working-set memory-budget approach from the Edge0 engine:

- Repository: https://github.com/Edge0-AI/Edge0
- Files referenced: `windows/serve/mem_budget.cc`, `windows/README.md`
- License: Apache License 2.0

Changes made for FastelCore:
- Windows hard working-set cap (`SetProcessWorkingSetSizeEx`) reused with the
  same 12.5% soft-floor / hard-max contract.
- Added an auto working-set budget derived from physical RAM, dense weights,
  expert weights and KV cache bytes.
- Added physical-core detection used for default inference thread count.

The Edge0-8B model artifact used by the app is
`Proairos/Edge0-8B-A1B-preview-AideMemo-GGUF`, a community Q4_K_M GGUF
conversion of `Edge0/Edge0-8B-A1B-preview` (Apache-2.0, base model
`inclusionAI/Ling-3.0-tiny-base`) with Recover-LoRA merged and the exact
router retained. Its LICENSE and NOTICE are preserved in the upstream model
repository.

## llama.cpp (MIT)

FastelCore links llama.cpp (`engine/third_party/llama.cpp`), MIT licensed.
