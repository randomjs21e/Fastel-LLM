"""Audit of existing SFT data for the new Fastel Gemma runs. Read-only."""
import json
from collections import Counter
from pathlib import Path

ROOT = Path(r"D:\Fastel\training\data\cleaned")
for f in sorted(ROOT.glob("*.jsonl")):
    n = 0
    empty = 0
    noans = 0
    long_cnt = 0
    sys_cnt = 0
    roles_bad = 0
    lens = []
    turns = Counter()
    srcs = Counter()
    with f.open(encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if not line:
                continue
            n += 1
            try:
                row = json.loads(line)
            except Exception:
                roles_bad += 1
                continue
            msgs = row.get("messages") or []
            asst = [m for m in msgs if m.get("role") == "assistant"]
            users = [m for m in msgs if m.get("role") == "user"]
            sysc = [m for m in msgs if m.get("role") == "system"]
            if sysc:
                sys_cnt += 1
            turns[len(msgs)] += 1
            if not users or not asst:
                roles_bad += 1
                continue
            text = (asst[-1].get("content") or "").strip()
            if not text:
                empty += 1
                continue
            if "No_answer." in text:
                noans += 1
            full = "".join((m.get("content") or "") for m in msgs)
            lens.append(len(full))
            srcs[row.get("source", "?")] += 1
    lens.sort()
    med = lens[len(lens) // 2] if lens else 0
    p90 = lens[int(len(lens) * 0.9)] if lens else 0
    print(f"{f.name}: n={n} empty={empty} no_answer={noans} bad_roles={roles_bad} "
          f"with_system={sys_cnt} median_chars={med} p90_chars={p90} "
          f"over1500chars={sum(1 for x in lens if x > 1500)}")
    print("   sources:", dict(srcs.most_common(6)))
    print("   turns:", dict(turns.most_common(4)))
