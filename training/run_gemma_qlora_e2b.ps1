# Overnight QLoRA for Fastel-Lite (Gemma 3n E2B).
# PATH B (working): load ORIGINAL bf16 weights from unsloth/gemma-3n-E2B-it with
# BitsAndBytesConfig so bnb quantizes itself (valid quant_state everywhere);
# laurel disabled (altup stays native 4-input, bnb-compatible).
$ErrorActionPreference = 'Continue'
$root = 'D:\Fastel\training'
Set-Location $root

$env:UV_CACHE_DIR = 'D:\uv-cache'
$env:HF_HOME = 'D:\hf-cache'
$env:HUGGINGFACE_HUB_CACHE = 'D:\hf-cache\hub'
$env:TRANSFORMERS_CACHE = 'D:\hf-cache\transformers'
$env:TMP = 'D:\temp'
$env:TEMP = 'D:\temp'
$env:PYTHONUTF8 = '1'
$env:PYTHONIOENCODING = 'utf-8'
$env:UNSLOTH_COMPILE_DISABLE = '1'
$env:UNSLOTH_FORCE_SINGLE_COMPILE_WORKER = '1'
$env:FASTEL_TRAIN_PROBE = '50'
$env:PYTORCH_CUDA_ALLOC_CONF = 'expandable_segments:True'

$py = Join-Path $root '.venv\Scripts\python.exe'
$statusFile = Join-Path $root 'gemma_e2b_status.json'
$base = 'unsloth/gemma-3n-E2B-it'

function Write-Status($state, $extra) {
  $obj = [ordered]@{
    state = $state
    updated_at = (Get-Date).ToString('o')
    base = $base
    adapter = 'D:\Fastel\training\checkpoints\fastel-gemma-e2b-lora'
    data = 'D:\Fastel\training\data\fastel_gemma_sft.jsonl'
    train_log = 'D:\Fastel\training\gemma_e2b_qlora.log'
  }
  foreach ($k in $extra.Keys) { $obj[$k] = $extra[$k] }
  $obj | ConvertTo-Json | Set-Content -Path $statusFile -Encoding UTF8
}

Write-Status 'running' @{ stage = 'train' }
try {
  & $py 'train_peft.py' `
    --base $base `
    --data 'data/fastel_gemma_sft.jsonl' `
    --out 'checkpoints/fastel-gemma-e2b-lora' `
    --epochs 1 --lr 3e-5 --max-seq 1024 --r 16 --grad-accum 4 `
    *> (Join-Path $root 'gemma_e2b_qlora.log')
  if ($LASTEXITCODE -ne 0) { throw "train_peft.py exit $LASTEXITCODE" }
  Write-Status 'done' @{ stage = 'finished' }
} catch {
  Write-Status 'failed' @{ error = $_.Exception.Message }
  exit 1
}
