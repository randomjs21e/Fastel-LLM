@echo off
rem Shared environment for the FastLLM training pipeline.
rem Everything heavy lives on D: so the system drive stays clean.
set UV_CACHE_DIR=D:\uv-cache
set HF_HOME=D:\hf-cache
set HUGGINGFACE_HUB_CACHE=D:\hf-cache\hub
set TRANSFORMERS_CACHE=D:\hf-cache\transformers
set TMP=D:\temp
set TEMP=D:\temp
set PYTHONUTF8=1
rem Windows: torch.compile and the multi-process compile worker can deadlock.
set UNSLOTH_COMPILE_DISABLE=1
set UNSLOTH_FORCE_SINGLE_COMPILE_WORKER=1
set PATH=D:\LocalAI\training\.venv\Scripts;%PATH%
