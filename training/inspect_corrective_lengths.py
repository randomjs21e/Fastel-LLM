import json
from pathlib import Path

from transformers import AutoTokenizer

BASE = r"D:/hf-cache/hub/models--Qwen--Qwen3-4B-Instruct-2507/snapshots/cdbee75f17c01a7cc42f958dc650907174af0554"
tok = AutoTokenizer.from_pretrained(BASE)
for name in ["fastel_corrective_mix.jsonl", "fastel_phase2_mix.jsonl"]:
    path = Path(r"D:\Fastel\training\data\cleaned") / name
    lens = []
    with path.open(encoding="utf-8") as f:
        for line in f:
            if not line.strip():
                continue
            row = json.loads(line)
            msgs = row["messages"]
            full = tok.apply_chat_template(msgs, tokenize=False, add_generation_prompt=False)
            ids = tok(full, add_special_tokens=False)["input_ids"]
            lens.append(min(len(ids), 1024))
    lens.sort()
    n = len(lens)
    avg = sum(lens) / n
    print(name, "n=", n, "avg_capped_len=", round(avg, 1), "p50=", lens[n // 2], "p90=", lens[int(n * 0.9)], "max=", lens[-1])
    print("  first20capped_avg=", round(sum(lens[:0] or [0]), 1))
