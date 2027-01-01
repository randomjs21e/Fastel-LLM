@echo off
call "%~dp0env.bat"
cd /d "%~dp0"
"D:\Fastel\training\.venv\Scripts\python.exe" train_qlora.py --merge %*
