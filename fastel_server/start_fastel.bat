@echo off
setlocal
set PYTHONIOENCODING=utf-8
if "%~1"=="" (
  python "%~dp0fastel_server.py" run
) else (
  python "%~dp0fastel_server.py" run %*
)
endlocal
