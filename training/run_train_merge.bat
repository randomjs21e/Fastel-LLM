@echo off
call "%~dp0env.bat"
cd /d "%~dp0"
"D:\LocalAI\training\.venv\Scripts\python.exe" train_qlora.py --merge %*
