# Gentle narrow QLoRA v2 (identity + Fastel app + our fixes ONLY).
# lr 3e-5, 2 epochs, r16 (lora_alpha 32) -> less overfitting than v1 (lr 1e-4, 3 epochs).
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
$env:FASTEL_TRAIN_PROBE = '40'
$env:PYTORCH_CUDA_ALLOC_CONF = 'expandable_segments:True'

$py = Join-Path $root '.venv\Scripts\python.exe'
$statusFile = Join-Path $root 'fastel_app_v2_status.json'
$base = 'D:/hf-cache/hub/models--Qwen--Qwen3-4B-Instruct-2507/snapshots/cdbee75f17c01a7cc42f958dc650907174af0554'

function Write-Status($state, $extra) {
  $obj = [ordered]@{
    state = $state
    updated_at = (Get-Date).ToString('o')
    adapter = 'D:\Fastel\training\checkpoints\fastel-app-v2-lora'
    out_dir = 'D:\Fastel\training\dist-fastel-app-v2'
    name = 'fastel-app-v2'
    data = 'D:\Fastel\training\data\fastel_app_qwen_sft_v2.jsonl'
    train_log = 'D:\Fastel\training\fastel_app_v2_qlora.log'
    merge_log = 'D:\Fastel\training\fastel_app_v2_merge.log'
  }
  foreach ($k in $extra.Keys) { $obj[$k] = $extra[$k] }
  $obj | ConvertTo-Json | Set-Content -Path $statusFile -Encoding UTF8
}

Write-Status 'running' @{ stage = 'train' }
try {
  & $py 'train_peft.py' `
    --base $base `
    --data 'data/fastel_app_qwen_sft_v2.jsonl' `
    --out 'checkpoints/fastel-app-v2-lora' `
    --epochs 2 --lr 3e-5 --max-seq 1024 --r 16 --grad-accum 4 `
    *> (Join-Path $root 'fastel_app_v2_qlora.log')
  if ($LASTEXITCODE -ne 0) { throw "train_peft.py exit $LASTEXITCODE" }

  Write-Status 'running' @{ stage = 'merge_export' }
  & $py 'merge_and_export.py' `
    --base $base `
    --adapter 'checkpoints/fastel-app-v2-lora' `
    --out 'dist-fastel-app-v2' `
    --name 'fastel-app-v2' `
    --quants 'Q4_K_M' `
    *> (Join-Path $root 'fastel_app_v2_merge.log')
  if ($LASTEXITCODE -ne 0) { throw "merge_and_export.py exit $LASTEXITCODE" }

  Write-Status 'done' @{ stage = 'finished' }
} catch {
  Write-Status 'failed' @{ error = $_.Exception.Message }
  exit 1
}
