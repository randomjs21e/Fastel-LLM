# Short corrective QLoRA pass for fastel-4b-unc (No_answer. + Fastel identity).
# Run detached:
#   Start-Process powershell.exe -WindowStyle Hidden -ArgumentList `
#     '-NoProfile','-ExecutionPolicy','Bypass','-File','D:\Fastel\training\run_corrective_qlora.ps1'
# Everything (adapter, merged weights, GGUF, logs) stays on D:. The flagship
# dist-fastel-4b-unc / dist-fastel-4b-sft and models/index.json are untouched.
# Native torch writes harmless warnings to stderr; treat only $LASTEXITCODE as
# failure (ErrorActionPreference=Stop would abort on the first warning).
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
# Log a probe line every 20 micro-batches so progress is visible early.
$env:FASTEL_TRAIN_PROBE = '20'
New-Item -ItemType Directory -Force -Path 'D:\temp' | Out-Null

$py = Join-Path $root '.venv\Scripts\python.exe'
$base = 'D:/hf-cache/hub/models--Qwen--Qwen3-4B-Instruct-2507/snapshots/cdbee75f17c01a7cc42f958dc650907174af0554'
$statusFile = Join-Path $root 'corrective_status.json'
$cli = 'D:\Fastel\build\engine-win-cuda\bin\fastel_cli.exe'

function Write-Status($state, $extra) {
  $obj = [ordered]@{
    state = $state
    updated_at = (Get-Date).ToString('o')
    adapter = 'D:\Fastel\training\checkpoints\fastel-4b-corrective-lora'
    gguf = 'D:\Fastel\training\dist-fastel-4b-corrective\fastel-4b-corrective-Q4_K_M.gguf'
    train_log = 'D:\Fastel\training\corrective_qlora.log'
    merge_log = 'D:\Fastel\training\corrective_merge.log'
    strategy = '1 epoch from checkpoints/fastel-4b-general-lora, LR 5e-5, max_seq 1024, grad_accum 4, max_steps 140, 522 rows'
  }
  foreach ($k in $extra.Keys) { $obj[$k] = $extra[$k] }
  $obj | ConvertTo-Json | Set-Content -Path $statusFile -Encoding UTF8
}

Write-Status 'running' @{ stage = 'train' }
try {
  & $py 'train_peft.py' `
    --base $base `
    --data 'data/cleaned/fastel_corrective_mix.jsonl' `
    --out 'checkpoints/fastel-4b-corrective-lora' `
    --init-adapter 'checkpoints/fastel-4b-general-lora' `
    --epochs 1 --lr 5e-5 --max-seq 1024 --r 16 --grad-accum 4 --max-steps 140 `
    *> (Join-Path $root 'corrective_qlora.log')
  if ($LASTEXITCODE -ne 0) { throw "train_peft.py exit $LASTEXITCODE" }

  Write-Status 'running' @{ stage = 'merge_export' }
  & $py 'merge_and_export.py' `
    --base $base `
    --adapter 'checkpoints/fastel-4b-corrective-lora' `
    --out 'dist-fastel-4b-corrective' `
    --name 'fastel-4b-corrective' `
    *> (Join-Path $root 'corrective_merge.log')
  if ($LASTEXITCODE -ne 0) { throw "merge_and_export.py exit $LASTEXITCODE" }

  $gguf = Join-Path $root 'dist-fastel-4b-corrective\fastel-4b-corrective-Q4_K_M.gguf'
  Write-Status 'running' @{ stage = 'eval' }
  & $cli 'chat' $gguf --prompt 'Fastel nədir?' --tokens 140 --ctx 4096 `
    *> (Join-Path $root 'corrective_eval_identity.log')
  & $cli 'chat' $gguf --prompt 'Novruz bayramı nədir?' --tokens 160 --ctx 4096 `
    *> (Join-Path $root 'corrective_eval_novruz.log')
  & $cli 'chat' $gguf --prompt 'Bakı şəhərinin tarixi nədir?' --tokens 160 --ctx 4096 `
    *> (Join-Path $root 'corrective_eval_baki.log')

  Write-Status 'done' @{ stage = 'finished' }
} catch {
  Write-Status 'failed' @{ error = $_.Exception.Message }
  exit 1
}
