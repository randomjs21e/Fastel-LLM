@echo off
call D:\LocalAI\training\env.bat
cd /d D:\LocalAI\training
echo === TRAIN START %DATE% %TIME% ===
"D:\LocalAI\training\.venv\Scripts\python.exe" train_peft.py --base D:/hf-cache/hub/models--Qwen--Qwen3-4B-Instruct-2507/snapshots/cdbee75f17c01a7cc42f958dc650907174af0554 --data data/fastel_az_sft.jsonl --out checkpoints/fastel-4b-az-lora --epochs 2 --lr 1e-4 --max-seq 768 --r 16 --grad-accum 4 > D:/LocalAI/training/qlora_fastel4b.log 2>&1
if errorlevel 1 exit /b 1
echo === MERGE START %DATE% %TIME% ===
"D:\LocalAI\training\.venv\Scripts\python.exe" merge_and_export.py --base D:/hf-cache/hub/models--Qwen--Qwen3-4B-Instruct-2507/snapshots/cdbee75f17c01a7cc42f958dc650907174af0554 --adapter checkpoints/fastel-4b-az-lora --out dist-fastel-4b-az --name fastel-4b-az > D:/LocalAI/training/merge_fastel4b.log 2>&1
if errorlevel 1 exit /b 2
echo === VERIFY START %DATE% %TIME% ===
"D:\LocalAI\training\.venv\Scripts\python.exe" verify_fastel4b.py D:\LocalAI\training\dist-fastel-4b-az\fastel-4b-az-Q4_K_M.gguf > D:/LocalAI/training/verify_fastel4b.log 2>&1
exit /b %ERRORLEVEL%
