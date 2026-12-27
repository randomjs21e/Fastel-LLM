"""Summarize speed_ab_results.jsonl into medians CSV + Markdown table."""
import csv, json, statistics
from collections import defaultdict

SRC = r"D:\LocalAI\benchmarks\speed_ab_results.jsonl"
OUT_CSV = r"D:\LocalAI\benchmarks\speed_ab_summary.csv"
OUT_MD = r"D:\LocalAI\benchmarks\speed_ab_summary.md"

groups = defaultdict(list)
with open(SRC, encoding="utf-8") as f:
    for line in f:
        if not line.strip():
            continue
        r = json.loads(line)
        if r.get("decode_tps") is not None:
            groups[(r["block"], r["eng"], r["model"])].append(r)


def med(rs, k):
    vals = [r[k] for r in rs if r.get(k) is not None]
    return round(statistics.median(vals), 2) if vals else None


by_bm = defaultdict(dict)
for (blk, eng, model), rs in groups.items():
    by_bm[(blk, model)][eng] = {
        "n": len(rs),
        "decode": med(rs, "decode_tps"),
        "prefill": med(rs, "prefill_tps"),
        "ttft_ms": med(rs, "ttft_ms"),
        "cap_gb": med(rs, "ws_cap_gb"),
        "rss_mb": med(rs, "rss_mb"),
        "all_decode": [r["decode_tps"] for r in rs],
    }

rows = []
for (blk, model), engs in sorted(by_bm.items()):
    bases = sorted({k.split("-", 1)[1] for k in engs})
    for b in bases:
        ok, nk = f"old-{b}", f"new-{b}"
        if ok not in engs or nk not in engs:
            continue
        o, n = engs[ok], engs[nk]
        sp = round(n["decode"] / o["decode"], 2) if (o["decode"] and n["decode"]) else None
        rows.append({
            "block": blk, "model": model,
            "old_decode": o["decode"], "new_decode": n["decode"], "speedup": sp,
            "old_runs": o["all_decode"], "new_runs": n["all_decode"],
            "old_prefill": o["prefill"], "new_prefill": n["prefill"],
            "old_ttft_ms": o["ttft_ms"], "new_ttft_ms": n["ttft_ms"],
            "old_cap_gb": o["cap_gb"], "new_cap_gb": n["cap_gb"],
            "old_rss_mb": o["rss_mb"], "new_rss_mb": n["rss_mb"],
        })

with open(OUT_CSV, "w", newline="", encoding="utf-8") as f:
    w = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
    w.writeheader()
    w.writerows(rows)


def fmt(v):
    return "-" if v is None else str(v)


lines = ["# Old vs New Fastel A/B (interleaved, medians)", "",
         "| Block | Model | Old tok/s | New tok/s | Speedup | Old TTFT ms | New TTFT ms | Old cap | New cap | Old RSS MB | New RSS MB |",
         "|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|"]
for r in rows:
    rss_o = fmt(round(r["old_rss_mb"])) if r["old_rss_mb"] is not None else "-"
    rss_n = fmt(round(r["new_rss_mb"])) if r["new_rss_mb"] is not None else "-"
    sp = (fmt(r["speedup"]) + "x") if r["speedup"] is not None else "-"
    lines.append(f"| {r['block']} | {r['model']} | {fmt(r['old_decode'])} | {fmt(r['new_decode'])} | {sp} | "
                 f"{fmt(r['old_ttft_ms'])} | {fmt(r['new_ttft_ms'])} | {fmt(r['old_cap_gb'])} GB | {fmt(r['new_cap_gb'])} GB | "
                 f"{rss_o} | {rss_n} |")
open(OUT_MD, "w", encoding="utf-8").write("\n".join(lines) + "\n")
print("\n".join(lines))
