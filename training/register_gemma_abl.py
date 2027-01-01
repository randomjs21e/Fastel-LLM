import json
from pathlib import Path

models = Path(r"D:\Fastel\models")
idx_p = models / "index.json"
entries = json.loads(idx_p.read_text(encoding="utf-8-sig")) if idx_p.exists() else []
f = models / "gemma-3-4b-it-abliterated-Q4_K_M.gguf"
found = False
for e in entries:
    if e.get("file") == f.name:
        found = True
        e.update({"name": "Gemma 3 4B Abliterated (Sansürsüz)", "bytes": f.stat().st_size, "quant": "Q4_K_M", "arch": "gemma3", "repo": "mradermacher/gemma-3-4b-it-abliterated-GGUF"})
if not found:
    entries.append({"file": f.name, "name": "Gemma 3 4B Abliterated (Sansürsüz)", "repo": "mradermacher/gemma-3-4b-it-abliterated-GGUF", "quant": "Q4_K_M", "bytes": f.stat().st_size, "addedAt": "2026-12-30T21:35:00", "arch": "gemma3"})
idx_p.write_text(json.dumps(entries, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
print("registered:", f.name, f.stat().st_size, "entries:", len(entries))
