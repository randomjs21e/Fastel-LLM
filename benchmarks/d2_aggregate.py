"""Aggregate d2_matrix.csv -> mean decode_tps per (engine, model, env) and markdown table."""
import csv, sys, collections, statistics, os

SRC = sys.argv[1] if len(sys.argv) > 1 else r"D:\exp\desktop\results\d2_matrix.csv"
groups = collections.OrderedDict()
with open(SRC, newline="", encoding="utf-8") as f:
    for row in csv.DictReader(f):
        key = (row["engine"], row["env"], row["model"])
        groups.setdefault(key, []).append(row)

models = []
for (_, _, m) in groups:
    if m not in models:
        models.append(m)
envs = []
for (e, env, _) in groups:
    if (e, env) not in envs:
        envs.append((e, env))

def num(v):
    try:
        return float(v)
    except Exception:
        return None

def mean_tps(rows):
    vals = [num(r["decode_tps"]) for r in rows]
    vals = [v for v in vals if v is not None and v > 0]
    return statistics.mean(vals) if vals else None

def mean_ttft(rows):
    vals = [num(r["ttft_ms"]) for r in rows if num(r["ttft_ms"]) is not None]
    return statistics.mean(vals) if vals else None

hdr = "| Model | " + " | ".join(f"{e}-{env} (tok/s)" for e, env in envs) + " |"
print(hdr)
print("|---|" + "---:|" * len(envs))
for m in models:
    cells = []
    for e, env in envs:
        rows = groups.get((e, env, m))
        v = mean_tps(rows) if rows else None
        cells.append(f"{v:.1f}" if v else "—")
    print(f"| {m} | " + " | ".join(cells) + " |")

print()
print("TTFT (ms, mean):")
print(hdr.replace("(tok/s)", "(ms)"))
print("|---|" + "---:|" * len(envs))
for m in models:
    cells = []
    for e, env in envs:
        rows = groups.get((e, env, m))
        v = mean_ttft(rows) if rows else None
        cells.append(f"{v:.0f}" if v else "—")
    print(f"| {m} | " + " | ".join(cells) + " |")

# per-group detail: run count, values, tokens
print()
print("Detail: engine env model -> runs (decode_tps values), n_tokens, vram")
for k, rows in groups.items():
    e, env, m = k
    vals = [r["decode_tps"] for r in rows]
    toks = [r["tokens_generated"] for r in rows]
    vram = [r["vram_bytes"] for r in rows]
    print(f"{e:7s} {env:11s} {m:24s} n={len(rows)} tps={vals} tok={toks} vram={vram[0] if vram else ''}")
