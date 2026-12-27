@echo off
call "%~dp0env.bat"

if not exist "D:\LocalAI\training\.venv\Scripts\python.exe" (
  echo Creating Python 3.11 virtualenv on D: ...
  uv venv "D:\LocalAI\training\.venv" --python 3.11
)

echo Upgrading pip ...
uv pip install --python "D:\LocalAI\training\.venv\Scripts\python.exe" --upgrade pip

echo Installing PyTorch (CUDA 12.4) ...
uv pip install --python "D:\LocalAI\training\.venv\Scripts\python.exe" torch torchvision --index-url https://download.pytorch.org/whl/cu124

echo Installing Unsloth + Triton ...
uv pip install --python "D:\LocalAI\training\.venv\Scripts\python.exe" unsloth triton-windows

echo Installing training stack ...
uv pip install --python "D:\LocalAI\training\.venv\Scripts\python.exe" datasets trl peft accelerate bitsandbytes huggingface_hub sentencepiece protobuf

echo INSTALL_DONE
