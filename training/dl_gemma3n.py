"""Download unsloth Gemma 3n 4-bit checkpoints for QLoRA training."""
import os

os.environ.setdefault("HF_HOME", r"D:\hf-cache")
os.environ.setdefault("HUGGINGFACE_HUB_CACHE", r"D:\hf-cache\hub")

from huggingface_hub import snapshot_download

for repo in [
    "unsloth/gemma-3n-E2B-it-bnb-4bit",
    "unsloth/gemma-3n-E4B-it-bnb-4bit",
]:
    print("downloading", repo, flush=True)
    path = snapshot_download(repo)
    print("OK", repo, "->", path, flush=True)
print("DOWNLOAD_ALL_DONE", flush=True)
