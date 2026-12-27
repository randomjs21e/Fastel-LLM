@echo off
call D:\LocalAI\training\env.bat
cd /d D:\LocalAI\training
"D:\LocalAI\training\.venv\Scripts\python.exe" train_peft.py --base D:/hf-cache/hub/models--Qwen--Qwen3-4B-Instruct-2507/snapshots/cdbee75f17c01a7cc42f958dc650907174af0554 --data data/fastel_az_sft.jsonl --out checkpoints/fastel-4b-az-lora --epochs 2 --lr 1e-4 --max-seq 768 --r 16 --grad-accum 4 > D:/LocalAI/training/qlora_fastel4b.log 2>&1
exit /b %ERRORLEVEL%
