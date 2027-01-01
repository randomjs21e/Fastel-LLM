@echo off
call D:\Fastel\training\env.bat
cd /d D:\Fastel\training
"D:\Fastel\training\.venv\Scripts\python.exe" merge_and_export.py --base D:/hf-cache/hub/models--Qwen--Qwen3-4B-Instruct-2507/snapshots/cdbee75f17c01a7cc42f958dc650907174af0554 --adapter checkpoints/fastel-4b-az-lora --out dist-fastel-4b-az --name fastel-4b-az > D:/Fastel/training/merge_fastel4b.log 2>&1
exit /b %ERRORLEVEL%
