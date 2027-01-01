"""Probe: what altup config fields exist and can we disable altup path?"""
import json
from pathlib import Path

snap = Path(r"D:\hf-cache\hub\models--unsloth--gemma-3n-E2B-it-bnb-4bit\snapshots\3d26ffdd2276698f582562bf01511aa625bc6f30")
cfg = json.loads((snap / "config.json").read_text(encoding="utf-8"))

def walk(d, path=""):
    for k, v in d.items():
        if isinstance(v, dict):
            walk(v, path + k + ".")
        elif any(s in k.lower() for s in ("altup", "laurel", "per_layer", "activation")):
            print(path + k, "=", v)

walk(cfg)
print("top keys:", list(cfg.keys()))
