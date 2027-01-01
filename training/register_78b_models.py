import json
from pathlib import Path

models = Path(r"D:\Fastel\models")
idx_p = models / "index.json"
entries = json.loads(idx_p.read_text(encoding="utf-8-sig")) if idx_p.exists() else []
by_file = {e.get("file"): e for e in entries}

def upsert(file, name, repo, quant, arch):
    p = models / file
    if not p.exists():
        print("missing:", file)
        return
    e = by_file.get(file)
    if e is None:
        e = {}
        entries.insert(0, e)
        by_file[file] = e
    e.update({"file": file, "name": name, "repo": repo, "quant": quant, "bytes": p.stat().st_size, "arch": arch,
              "addedAt": "2026-12-30T20:15:00"})

upsert("Qwen3-8B-Q4_K_M.gguf", "Qwen3-8B (8B · Thinking)", "Qwen/Qwen3-8B-GGUF (rəsmi)", "Q4_K_M", "qwen3")
upsert("Qwen2.5-7B-Instruct-Q4_K_M.gguf", "Qwen2.5-7B-Instruct (7B)", "bartowski/Qwen2.5-7B-Instruct-GGUF", "Q4_K_M", "qwen2")
idx_p.write_text(json.dumps(entries, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
print("index entries:", [(e.get("file"), e.get("name")) for e in entries])
