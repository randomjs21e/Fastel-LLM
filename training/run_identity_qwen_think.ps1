# Second own model: Fastel-4B (Thinking) — same narrow v3 facts with <think>...</think> blocks.
$ErrorActionPreference = 'Continue'
$root = 'D:\Fastel\training'
Set-Location $root

$env:UV_CACHE_DIR = 'D:\uv-cache'
$env:HF_HOME = 'D:\hf-cache'
$env:HUGGINGFACE_HUB_CACHE = 'D:\hf-cache\hub'
$env:TRANSFORMERS_CACHE = 'D:\hf-cache\transformers'
$env:HF_HUB_OFFLINE = '1'
$env:TRANSFORMERS_OFFLINE = '1'
$env:TMP = 'D:\temp'
$env:TEMP = 'D:\temp'
$env:PYTHONUTF8 = '1'
$env:PYTHONIOENCODING = 'utf-8'
$env:FASTEL_TRAIN_PROBE = '20'
$env:PYTORCH_CUDA_ALLOC_CONF = 'expandable_segments:True'

$py = Join-Path $root '.venv\Scripts\python.exe'
$statusFile = Join-Path $root 'fastel_app_think_status.json'
$base = 'D:/hf-cache/hub/models--Qwen--Qwen3-4B-Instruct-2507/snapshots/cdbee75f17c01a7cc42f958dc650907174af0554'

function Write-Status($state, $extra) {
  $obj = [ordered]@{
    state = $state
    updated_at = (Get-Date).ToString('o')
    adapter = 'D:\Fastel\training\checkpoints\fastel-app-think-lora'
    out_dir = 'D:\Fastel\training\dist-fastel-think'
    name = 'fastel-think'
    data = 'D:\Fastel\training\data\fastel_app_think_sft.jsonl'
    train_log = 'D:\Fastel\training\fastel_app_think_qlora.log'
    merge_log = 'D:\Fastel\training\fastel_app_think_merge.log'
  }
  foreach ($k in $extra.Keys) { $obj[$k] = $extra[$k] }
  $obj | ConvertTo-Json | Set-Content -Path $statusFile -Encoding UTF8
}

Write-Status 'running' @{ stage = 'train' }
try {
  & $py 'train_peft.py' `
    --base $base `
    --data 'data/fastel_app_think_sft.jsonl' `
    --out 'checkpoints/fastel-app-think-lora' `
    --epochs 5 --lr 1.5e-4 --max-seq 1024 --r 16 --batch-size 4 --grad-accum 1 `
    *> (Join-Path $root 'fastel_app_think_qlora.log')
  if ($LASTEXITCODE -ne 0) {
    Write-Status 'running' @{ stage = 'train_retry_bs2'; note = 'bs4 failed, retrying bs2 ga2' }
    & $py 'train_peft.py' `
      --base $base `
      --data 'data/fastel_app_think_sft.jsonl' `
      --out 'checkpoints/fastel-app-think-lora' `
      --epochs 5 --lr 1.5e-4 --max-seq 1024 --r 16 --batch-size 2 --grad-accum 2 `
      *>> (Join-Path $root 'fastel_app_think_qlora.log')
    if ($LASTEXITCODE -ne 0) { throw "train_peft.py exit $LASTEXITCODE" }
  }

  Write-Status 'running' @{ stage = 'merge_export' }
  & $py 'merge_and_export.py' `
    --base $base `
    --adapter 'checkpoints/fastel-app-think-lora' `
    --out 'dist-fastel-think' `
    --name 'fastel-think' `
    --quants 'Q4_K_M' `
    *> (Join-Path $root 'fastel_app_think_merge.log')
  if ($LASTEXITCODE -ne 0) { throw "merge_and_export.py exit $LASTEXITCODE" }

  Write-Status 'done' @{ stage = 'finished' }
} catch {
  Write-Status 'failed' @{ error = $_.Exception.Message }
  exit 1
}
