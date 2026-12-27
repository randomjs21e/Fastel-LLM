#!/usr/bin/env python3
"""Publish the FastLLM 2.3 weights and model card to Hugging Face.

    set HF_TOKEN=hf_...
    python publish/push_hf.py --repo fastel/fastellm-2.3-gguf --folder dist
    python publish/push_hf.py --repo fastel/fastellm-2.3-lora --folder checkpoints/fastellm-2.3-lora
"""
from __future__ import annotations

import argparse
import os
from pathlib import Path

from huggingface_hub import HfApi


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", required=True)
    ap.add_argument("--folder", required=True)
    ap.add_argument("--card", default="MODEL_CARD.md")
    args = ap.parse_args()

    token = os.environ.get("HF_TOKEN")
    if not token:
        raise SystemExit("Set HF_TOKEN first.")

    folder = Path(args.folder)
    if not folder.exists():
        raise SystemExit(f"Folder not found: {folder}")

    card = Path(args.card)
    if card.exists():
        target = folder / "README.md"
        target.write_text(card.read_text(encoding="utf-8"), encoding="utf-8")

    api = HfApi(token=token)
    api.create_repo(repo_id=args.repo, repo_type="model", exist_ok=True)
    api.upload_folder(repo_id=args.repo, folder_path=str(folder), repo_type="model")
    print(f"Published https://huggingface.co/{args.repo}")


if __name__ == "__main__":
    main()
