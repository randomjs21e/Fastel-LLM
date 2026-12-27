#!/bin/bash
cd /d/exp/desktop/work/bench || exit 1
M="qwen25-1.5b-instruct,qwen25-1.5b-abl,qwen3-4b-2507,qwen3-4b-2507-abl,gemma3-4b,gemma3-4b-abl,edge0-8b,fastellm-2.3-lite"
LOG=/d/exp/desktop/results/matrix_run.log
OUT=/d/exp/desktop/results/driver.log
run() { echo "### $(date +%H:%M:%S) $*" >> "$OUT"; "$@" >> "$LOG" 2>&1; echo "### exit=$? $(date +%H:%M:%S)" >> "$OUT"; }
run python bench.py ollama --host 127.0.0.1:11435 --env gpu-default --models "$M" --device gpu --runs 2
run python bench.py ollama --host 127.0.0.1:11436 --env gpu-tuned --models "$M" --device gpu --runs 2
echo "### GPU OLLAMA DONE $(date +%H:%M:%S)" >> "$OUT"
