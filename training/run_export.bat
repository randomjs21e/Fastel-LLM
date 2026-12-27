@echo off
call "%~dp0env.bat"
cd /d "%~dp0"

set QUANTIZE=D:\LocalAI\tools\llama-quantize\llama-quantize.exe

"D:\LocalAI\training\.venv\Scripts\python.exe" merge_and_export.py ^
  --adapter checkpoints/fastellm-2.3-lora ^
  --out dist ^
  --quantize "%QUANTIZE%"
