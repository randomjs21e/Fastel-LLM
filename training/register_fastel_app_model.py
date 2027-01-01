"""Copy the new Fastel-4B model into the app library and register it."""
import json
import shutil
from datetime import datetime
from pathlib import Path

SRC = Path(r"D:\Fastel\training\dist-fastel-app\fastel-app-Q4_K_M.gguf")
MODELS = Path(r"D:\Fastel\models")
TARGET = MODELS / "fastel-4b-app-Q4_K_M.gguf"
INDEX = MODELS / "index.json"

if not SRC.exists():
    raise SystemExit(f"GGUF not found: {SRC}")

shutil.copy2(SRC, TARGET)
print("copied ->", TARGET, TARGET.stat().st_size)

entries = json.loads(INDEX.read_text(encoding="utf-8-sig")) if INDEX.exists() else []
name = "Fastel-4B (Öz modelimiz · App)"
found = False
for e in entries:
    if e.get("file") == TARGET.name:
        found = True
        e["name"] = name
        e["bytes"] = TARGET.stat().st_size
        e["arch"] = "qwen3"
        e["quant"] = "Q4_K_M"
if not found:
    entries.insert(
        0,
        {
            "file": TARGET.name,
            "name": name,
            "repo": "Fastel · local QLoRA on Qwen3-4B",
            "quant": "Q4_K_M",
            "bytes": TARGET.stat().st_size,
            "addedAt": datetime.now().isoformat(),
            "arch": "qwen3",
        },
    )
INDEX.write_text(json.dumps(entries, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
print("registered in index.json:", [e.get("file") for e in entries])
