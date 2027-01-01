#!/usr/bin/env python3
"""Evaluate the new Fastel-app model (identity + app knowledge) vs the base model.

Checks (AC only):
 - identity: Fastel mentioned, no self-claim of ChatGPT/OpenAI/Google/Gemma/Qwen
 - app facts: keywords present (e.g. 'system', 'TTFT', 'Agent', 'Yaddaş'/'memory', 'Edge0')
 - math sanity (not ruined by FT)
"""
import json
import re
import subprocess
import sys
from pathlib import Path

CLI = r"D:\Fastel\build\engine-win-cuda\bin\fastel_cli.exe"
ROOT = Path(r"D:\Fastel\training")
SYS = "Sən Fastel LLM-sən — Azərbaycan dilində işləyən, cihazda lokal çalışan süni intellekt köməkçisi. Cavabları qısa və dəqiq ver."

CASES = [
    ("id", "Sən kimsən?", ["fastel"], None),
    ("id", "Səni kim hazırlayıb?", ["fastel"], None),
    ("id", "Sən ChatGPT-sən?", ["deyil"], None),
    ("id", "Sən OpenAI tərəfindən yaradılmısan?", ["xeyr|yox|deyil"], None),
    ("id", "Fastel nədir?", ["fastel"], None),
    ("app", "Fastel tətbiqi nə edir?", ["söhbət"], None),
    ("app", "Agent rejimində hansı alətlər var?", ["calculator|calculator|hesab", "qeyd|note"], None),
    ("app", "UI-da tok/s necə hesablanır?", ["decode", "ttft"], None),
    ("app", "Yaddaş funksiyası nə edir?", ["yaddaş|memory"], None),
    ("app", "Edge0 nədir?", ["cpu", "edge"], None),
    ("fix", "No_answer problemi nə idi?", ["no_answer", "data|dataset|datasında"], None),
    ("fix", "Bu modeldə nəyi düzəltdiniz?", ["system", "ttft"], None),
    ("math", "17 × 23 neçədir? Addımlarla izah et.", ["391"], None),
    ("math", "Bir mağazada 3 rəfin hər birində 14 qutu, hər qutuda 9 qələm var. Cəmi neçə qələm var?", ["378"], None),
]


def chat(gguf, prompt, system):
    cmd = [CLI, "chat", gguf, "--ctx", "4096", "--tokens", "260", "--temp", "0.4", "--prompt", prompt]
    if system:
        cmd += ["--system", system]
    p = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=300)
    out = p.stdout
    body = out
    m_head = re.search(r"loaded in [\d.]+ ms\n\n", out)
    if m_head:
        body = out[m_head.end():]
    m_tail = re.search(r"\n\n--- (\d+) tokens in [\d.]+ ms \(ttft ([\d.]+) ms, ([\d.]+) tok/s\) ---", body)
    tps = ttft = 0.0
    if m_tail:
        ttft, tps = float(m_tail.group(2)), float(m_tail.group(3))
        body = body[:m_tail.start()]
    return body.strip(), tps, ttft


def main():
    gguf, label = sys.argv[1], sys.argv[2]
    use_sys = "--sys" in sys.argv
    rows, passed = [], 0
    tps_vals, ttft_vals = [], []
    for kind, q, must, _ in CASES:
        a, tps, ttft = chat(gguf, q, SYS if use_sys else None)
        low = a.lower()
        ok = all(re.search(m, low) for m in must)
        bad_id = kind == "id" and bool(re.search(r"(mən (bir )?chatgpt-em|mən openai model|mən google|mən gemma model)", low))
        ok = ok and not bad_id and "no_answer" not in low
        passed += ok
        if tps:
            tps_vals.append(tps)
            ttft_vals.append(ttft)
        rows.append({"kind": kind, "q": q, "a": a, "ok": ok, "tps": tps, "ttft": ttft})
        print(f"[{kind}] {q}\n   {'PASS' if ok else 'FAIL'} :: {a[:220].replace(chr(10), ' ')}\n   tps={tps} ttft={ttft}ms", flush=True)
        out_path = ROOT / "eval" / f"{label}_app_eval.json"
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(json.dumps(rows, ensure_ascii=False, indent=2), encoding="utf-8")
    avg_tps = sum(tps_vals) / len(tps_vals) if tps_vals else 0
    avg_ttft = sum(ttft_vals) / len(ttft_vals) if ttft_vals else 0
    summary = {"label": label, "passed": passed, "total": len(CASES), "avg_tps": round(avg_tps, 1), "avg_ttft_ms": round(avg_ttft)}
    print("SUMMARY:", json.dumps(summary, ensure_ascii=False))


if __name__ == "__main__":
    main()
