@echo off
call "%~dp0env.bat"

echo Reinstalling CUDA 13.2 PyTorch for the RTX 4060 ...
uv pip install --python "D:\LocalAI\training\.venv\Scripts\python.exe" --reinstall torch==2.14.1+cu132 torchvision --index-url https://download.pytorch.org/whl/cu132

echo TORCH_CUDA_DONE
