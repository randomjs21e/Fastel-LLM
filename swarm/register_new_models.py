import json, os, time
from pathlib import Path

MODELS = Path(r"D:\Fastel\models")
LOCK = Path(r"D:\Fastel\swarm\locks\models.lock")

# (file, name, repo, quant, arch, priority)
WANTED = [
    ("Qwen3-30B-A3B-Instruct-2507-UD-Q4_K_XL.gguf", "Qwen3-30B-A3B (30B-A3B · Q4)", "unsloth/Qwen3-30B-A3B-Instruct-2507-GGUF", "UD-Q4_K_XL", "qwen3moe", 10),
    ("GLM-4.7-Flash-UD-Q4_K_XL.gguf", "GLM-4.7-Flash (31B · Q4)", "unsloth/GLM-4.7-Flash-GGUF", "UD-Q4_K_XL", "glm4_moe_lite", 20),
    ("Qwen3-Next-80B-A3B-Instruct-UD-Q2_K_XL.gguf", "Qwen3-Next-80B-A3B (80B · Q2_K_XL)", "unsloth/Qwen3-Next-80B-A3B-Instruct-GGUF", "UD-Q2_K_XL", "qwen3_next", 30),
    ("gpt-oss-120b-MXFP4.gguf", "gpt-oss-120b (MoE · MXFP4)", "ggml-org/gpt-oss-120b-GGUF", "MXFP4", "gpt-oss", 40),
    ("gemma-4-E2B-it-Q4_K_M.gguf", "Gemma 4 E2B-it (Telefon · 4B sinfi)", "unsloth/gemma-4-E2B-it-GGUF", "Q4_K_M", "gemma4", 50),
    ("Qwen2.5-7B-Instruct-Q4_K_M.gguf", "Qwen2.5-7B-Instruct (7B)", "bartowski/Qwen2.5-7B-Instruct-GGUF", "Q4_K_M", "qwen2", 60),
]

def acquire():
    for _ in range(30):
        try:
            fd = os.open(str(LOCK), os.O_CREAT | os.O_EXCL | os.O_WRONLY)
            os.write(fd, str(os.getpid()).encode())
            os.close(fd)
            return True
        except FileExistsError:
            time.sleep(1)
    return False

def main():
    assert acquire(), "models.lock busy"
    try:
        old = {}
        idxp = MODELS / "index.json"
        if idxp.exists():
            try:
                for e in json.loads(idxp.read_text(encoding="utf-8-sig")):
                    old[e.get("file")] = e
            except Exception:
                pass
        entries = []
        for file, name, repo, quant, arch, prio in WANTED:
            p = MODELS / file
            if not p.exists():
                print("missing:", file)
                continue
            size = p.stat().st_size
            e = old.get(file, {})
            entries.append({
                "file": file, "name": name, "repo": repo, "quant": quant,
                "bytes": size, "addedAt": e.get("addedAt") or time.strftime("%Y-%m-%dT%H:%M:%S"),
                "arch": arch, "priority": prio,
            })
            print(f"ok {size/1e9:7.2f} GB  {file}")
        entries.sort(key=lambda e: e["priority"])
        idxp.write_text(json.dumps(entries, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
        print("wrote index.json entries:", len(entries))
    finally:
        try:
            LOCK.unlink()
        except OSError:
            pass

if __name__ == "__main__":
    main()
