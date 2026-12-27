@echo off
call "%~dp0env.bat"
cd /d "%~dp0"

set QUANTIZE=D:\LocalAI\tools\llama-quantize\llama-quantize.exe

"D:\LocalAI\training\.venv\Scripts\python.exe" merge_and_export.py ^
  --base D:\LocalAI\training\models\gemma-3-1b-full ^
  --adapter checkpoints/fastellm-2.3-1b-lora-v2 ^
  --out dist-1b-v2 ^
  --quantize "%QUANTIZE%"
