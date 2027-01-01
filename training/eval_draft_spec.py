#!/usr/bin/env python3
"""AC benchmark + correctness check for lossless draft-model speculative decoding.

Usage:
  python training/eval_draft_spec.py <target.gguf> [draft.gguf] [cli.exe]

Runs ONLY on AC power with an idle GPU. Reports decode tok/s (after TTFT),
acceptance rate, and greedy / multi-turn consistency checks.
"""
import json
import re
import subprocess
import sys
from pathlib import Path

import psutil

DEFAULT_CLI = r"D:\Fastel\build\engine-win-cuda-v2\bin\fastel_cli.exe"
DEFAULT_DRAFT = r"D:\Fastel\models\drafts\Qwen3-0.6B-Q4_K_M.gguf"
OUT_JSON = Path(r"D:\Fastel\training\eval\draft_spec_ab.json")

PROMPTS = [
    ("prose", "Bakı şəhəri haqqında qısa, maraqlı bir mətn yaz (5-6 cümle)."),
    ("code", "Python-da iki mətnin Levenshtein məsafəsini hesablayan funksiya yaz və qısa izah et."),
    ("math", "Bir sinifdə 28 şagird var. Hər şagird 3 dəftər alıb. Cəmi neçə dəftər alınıb? Addımlarla izah et."),
    ("chat", "İnternet olmadan işləyən süni intellekt nəyə görə faydalıdır? Qısa izah et."),
]


def check_ac():
    b = psutil.sensors_battery()
    if b is not None and not b.power_plugged:
        raise SystemExit("Refusing to benchmark on battery: plug in AC.")


def run_cli(cli, target, args, timeout=300):
    cmd = [cli] + args
    p = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=timeout)
    return p.stdout, p.stderr, p.returncode


def parse_chat(out):
    m_head = re.search(r"loaded in ([\d.]+) ms\r?\n\r?\n", out)
    body = out[m_head.end():] if m_head else out
    mt = re.search(r"\r?\n\r?\n--- (\d+) tokens in ([\d.]+) ms \(ttft ([\d.]+) ms, ([\d.]+) tok/s\) ---", body)
    ntok, tps, ttft = 0, 0.0, 0.0
    if mt:
        ntok, tps, ttft = int(mt.group(1)), float(mt.group(4)), float(mt.group(3))
        body = body[:mt.start()]
    acc = re.search(r"draft model spec: (\d+)/(\d+) accepted \(([\d.]+)%\)", out)
    acc_str = f"{acc.group(1)}/{acc.group(2)} ({acc.group(3)}%)" if acc else ""
    return body.strip(), tps, ttft, ntok, acc_str


def main():
    check_ac()
    target = sys.argv[1]
    draft = sys.argv[2] if len(sys.argv) > 2 else DEFAULT_DRAFT
    cli = sys.argv[3] if len(sys.argv) > 3 else DEFAULT_CLI
    if not Path(cli).exists():
        raise SystemExit(f"CLI not found: {cli}")
    if not Path(draft).exists():
        raise SystemExit(f"Draft GGUF not found: {draft}")

    modes = [
        ("base_spec0", ["--spec", "0"]),
        ("app_spec4", ["--spec", "4"]),
        ("draft_m3", ["--spec", "0", "--draft", draft, "--draft-max", "3"]),
        ("draft_m4", ["--spec", "0", "--draft", draft, "--draft-max", "4"]),
        ("draft_m6", ["--spec", "0", "--draft", draft, "--draft-max", "6"]),
    ]
    results = {}
    for mname, extra in modes:
        tps_list, ttft_list, texts = [], [], []
        print(f"\n=== MODE {mname} ===", flush=True)
        for kind, q in PROMPTS:
            out, err, rc = run_cli(cli, target, ["chat", target, "--ctx", "4096", "--tokens", "220", "--temp", "0.4", "--prompt", q] + extra)
            body, tps, ttft, ntok, acc = parse_chat(out)
            tps_list.append(tps)
            ttft_list.append(ttft)
            texts.append(body)
            print(f"  [{kind}] tps={tps} ttft={ttft}ms ntok={ntok} acc={acc} rc={rc}", flush=True)
            print(f"    {body[:160].replace(chr(10), ' ')}", flush=True)
        results[mname] = {"avg_tps": round(sum(tps_list) / len(tps_list), 2), "avg_ttft_ms": round(sum(ttft_list) / len(ttft_list)), "texts": texts, "per_prompt_tps": tps_list}
        print(f"  -> AVG tps={results[mname]['avg_tps']} ttft={results[mname]['avg_ttft_ms']}ms", flush=True)

    # Correctness 1: greedy (temp 0) must match base greedy closely (KV integrity proof)
    print("\n=== CORRECTNESS: greedy base vs greedy draft ===", flush=True)
    qg = "Python-da FizzBuzz funksiyasını yaz (1-dən 20-yə qədər). Yalnız kod ver."
    out_b, _, _ = run_cli(cli, target, ["chat", target, "--ctx", "4096", "--tokens", "200", "--temp", "0", "--prompt", qg, "--spec", "0"])
    out_d, _, _ = run_cli(cli, target, ["chat", target, "--ctx", "4096", "--tokens", "200", "--temp", "0", "--prompt", qg, "--spec", "0", "--draft", draft, "--draft-max", "4"])
    gb, tps_b, _, _, _ = parse_chat(out_b)
    gd, tps_d, _, _, acc_d = parse_chat(out_d)
    common = sum(1 for a, b in zip(gb, gd) if a == b)
    ratio = (common / max(len(gb), len(gd), 1))
    print(f"greedy base tps={tps_b}, draft tps={tps_d}, acc={acc_d}, prefix/similarity={ratio:.2f}, exact_equal={gb == gd}", flush=True)

    # Correctness 2: multi-turn with draft (tests draft KV rollback + prefix reuse)
    print("\n=== CORRECTNESS: multi-turn (2 turns) with draft ===", flush=True)
    out_m, _, _ = run_cli(cli, target, ["chat", target, "--ctx", "4096", "--tokens", "120", "--temp", "0.3", "--multi", "--prompt", "Sən kimsən?", "--spec", "0", "--draft", draft, "--draft-max", "4"])
    print(out_m[-1100:], flush=True)
    results["_greedy_check"] = {"base": gb, "draft": gd, "similarity": round(ratio, 3), "base_tps": tps_b, "draft_tps": tps_d}
    results["_multi_out"] = out_m[-1500:]

    OUT_JSON.parent.mkdir(parents=True, exist_ok=True)
    OUT_JSON.write_text(json.dumps(results, ensure_ascii=False, indent=2), encoding="utf-8")
    print("\nSUMMARY:")
    for m, _ in modes:
        print(f"  {m}: {results[m]['avg_tps']} tok/s (TTFT {results[m]['avg_ttft_ms']} ms)")


if __name__ == "__main__":
    main()
