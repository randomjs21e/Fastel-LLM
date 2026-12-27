#!/bin/bash
# D2 matrix driver: sequential GPU + CPU passes, checkpointed CSV
cd /d/exp/desktop/work/bench || exit 1
M="qwen25-1.5b-instruct,qwen25-1.5b-abl,qwen3-4b-2507,qwen3-4b-2507-abl,gemma3-4b,gemma3-4b-abl,edge0-8b,fastellm-2.3-lite"
VK="D:/LocalAI/build/engine-win-vk/bin/Release/fastel_cli.exe"
CUDA="D:/LocalAI/build/engine-win-cuda/bin/fastel_cli.exe"
LOG=/d/exp/desktop/results/matrix_run.log
OUT=/d/exp/desktop/results/driver.log
: > "$OUT"
run() { echo "### $(date +%H:%M:%S) $*" >> "$OUT"; "$@" >> "$LOG" 2>&1; echo "### exit=$? $(date +%H:%M:%S)" >> "$OUT"; }

run python bench.py ollama --host 127.0.0.1:11435 --env gpu-default --models "$M" --device gpu --runs 2
run python bench.py ollama --host 127.0.0.1:11436 --env gpu-tuned --models "$M" --device gpu --runs 2
run python bench.py fastel --exe "$VK" --env gpu-vulkan --models "$M" --runs 2
run python bench.py fastel --exe "$CUDA" --env gpu-cuda --models "$M" --runs 2
run python bench.py ollama --host 127.0.0.1:11435 --env cpu --models "$M" --device cpu --runs 2
run python bench.py fastel --exe "$VK" --env cpu --models "$M" --cpu --runs 2
echo "### ALL DONE $(date +%H:%M:%S)" >> "$OUT"
