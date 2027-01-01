# 4-step smoke test for identity/app SFT on Gemma 3n E2B (proves memory + backward works).
$ErrorActionPreference = 'Continue'
Set-Location 'D:\Fastel\training'
$env:HF_HOME = 'D:\hf-cache'
$env:HUGGINGFACE_HUB_CACHE = 'D:\hf-cache\hub'
$env:TRANSFORMERS_CACHE = 'D:\hf-cache\transformers'
$env:TMP = 'D:\temp'
$env:TEMP = 'D:\temp'
$env:PYTHONUTF8 = '1'
$env:PYTHONIOENCODING = 'utf-8'
$env:PYTORCH_CUDA_ALLOC_CONF = 'expandable_segments:True'
$env:FASTEL_TRAIN_PROBE = '4'
$env:CUDA_LAUNCH_BLOCKING = '1'
$py = 'D:\Fastel\training\.venv\Scripts\python.exe'
$base = 'unsloth/gemma-3n-E2B-it'
& $py 'train_peft.py' `
  --base $base `
  --data 'data/fastel_app_identity_sft.jsonl' `
  --out 'D:\temp\fastel_id_smoke_lora' `
  --epochs 1 --lr 5e-5 --max-seq 512 --r 16 --grad-accum 4 --max-steps 4 `
  *> 'D:\Fastel\training\identity_smoke.log'
Write-Output "SMOKE_EXIT=$LASTEXITCODE"
Get-Content 'D:\Fastel\training\identity_smoke.log' -Tail 12
