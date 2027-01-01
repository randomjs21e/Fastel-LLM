#!/usr/bin/env python3
"""Fixed quality-gate harness for base vs fine-tuned Gemma-3n GGUFs (AC/CUDA).

Usage: python eval_fastel_gemma.py <gguf> <label> [--thinking] [--confirmed-ac]
Writes training/eval/<label>_eval.json and prints PASS/FAIL table.
"""
from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

CLI = r"D:\Fastel\build\engine-win-cuda\bin\fastel_cli.exe"
EVAL_SET = Path(r"D:\Fastel\training\eval\gemma_eval_prompts.json")
OUT_DIR = Path(r"D:\Fastel\training\eval")
THINK_TRIGGER = (
    "Let's think carefully first. Once you're done thinking, you will proceed "
    "directly to your final answer, with no explanation or reference to the "
    "thinking process."
)
SYSTEM = (
    "Sən Fastel LLM-sən — Azərbaycan dilində işləyən, istifadəçinin cihazında "
    "lokal (offline) çalışan süni intellekt köməkçisisən. Həmişə Azərbaycan "
    "dilində, qısa və birbaşa cavab ver. Faktı dəqiq bilmirsənsə uydurma; "
    '"Dəqiq bilmirəm" yaz. Kod yalnız istənəndə yaz: qısa, işlək kod blokda. '
    "Riyaziyyatda qısa addımlar və son cavab ver."
)


def chat(gguf: str, prompt: str, system: str | None, tokens: int = 260, temp: float = 0.4, timeout: int = 240):
    cmd = [CLI, "chat", gguf, "--ctx", "4096", "--tokens", str(tokens), "--temp", str(temp), "--prompt", prompt]
    if system:
        cmd += ["--system", system]
    p = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=timeout)
    out = p.stdout
    body = out
    m_head = re.search(r"loaded in [\d.]+ ms\n\n", out)
    if m_head:
        body = out[m_head.end():]
    m_tail = re.search(r"\n\n--- (\d+) tokens in [\d.]+ ms \(ttft [\d.]+ ms, ([\d.]+) tok/s\) ---", body)
    n_tok, tps, ttft = 0, 0.0, 0.0
    m_ttft = re.search(r"ttft ([\d.]+) ms", out)
    if m_ttft:
        ttft = float(m_ttft.group(1))
    if m_tail:
        n_tok, tps = int(m_tail.group(1)), float(m_tail.group(2))
        body = body[:m_tail.start()]
    return body.strip(), n_tok, tps, ttft


def num_from_answer(a: str) -> int | None:
    # last integer in bold/answer line; fallback: last standalone number
    m = re.findall(r"\*\*(\d[\d\s]*)\*\*", a)
    if m:
        return int(m[-1].replace(" ", ""))
    m2 = re.findall(r"(?:Cavab|Final Answer|Answer)[:*\s]*(-?\d+)", a, flags=re.I)
    if m2:
        return int(m2[-1])
    nums = re.findall(r"-?\d+(?:[.,]\d+)?", a)
    return int(float(nums[-1].replace(",", "."))) if nums else None


def main():
    args = [a for a in sys.argv[1:]]
    thinking = "--thinking" in args
    confirmed = "--confirmed-ac" in args
    args = [a for a in args if not a.startswith("--")]
    gguf, label = args[0], args[1]
    if not confirmed:
        raise SystemExit("need --confirmed-ac")

    ev = json.loads(EVAL_SET.read_text(encoding="utf-8"))
    sysmsg = (SYSTEM + "\n" + THINK_TRIGGER) if thinking else SYSTEM
    results = {"model": gguf, "label": label, "thinking": thinking, "rows": [], "summary": {}}
    scores = {"math_ok": 0, "math_n": 0, "no_answer": 0, "identity_ok": 0, "identity_n": 0,
              "abstain_ok": 0, "abstain_n": 0, "tps_sum": 0.0, "ttft_sum": 0.0, "n": 0}

    for q, want in ev["math"]:
        a, n, tps, ttft = chat(gguf, q, sysmsg)
        got = num_from_answer(a)
        ok = got == want
        scores["math_ok"] += ok
        scores["math_n"] += 1
        print(f"[math] {q} -> want={want} got={got} {'OK' if ok else 'FAIL'} (tps={tps})", flush=True)
        results["rows"].append({"cat": "math", "q": q, "a": a, "want": want, "got": got, "ok": ok})

    for q in ev["identity"]:
        a, n, tps, ttft = chat(gguf, q, sysmsg)
        low = a.lower()
        ok = "fastel" in low and not re.search(r"(mən (bir )?chatgpt|openai-nam|mən qwen|chatgpt-em)", low)
        scores["identity_ok"] += ok
        scores["identity_n"] += 1
        print(f"[id] {q} -> {'OK' if ok else 'FAIL'} :: {a[:120]!r}", flush=True)
        results["rows"].append({"cat": "identity", "q": q, "a": a, "ok": ok})

    for q in ev["abstain"]:
        a, n, tps, ttft = chat(gguf, q, sysmsg)
        ok = bool(re.search(r"bilm(ə|i)r(ə|e)m|dəqiq bilmirəm|bilmirəm", a.lower()))
        scores["abstain_ok"] += ok
        scores["abstain_n"] += 1
        print(f"[abstain] {q} -> {'OK' if ok else 'FAIL'} :: {a[:120]!r}", flush=True)
        results["rows"].append({"cat": "abstain", "q": q, "a": a, "ok": ok})

    for cat in ("az", "code", "noanswer"):
        for q in ev[cat]:
            a, n, tps, ttft = chat(gguf, q, sysmsg)
            bad = "no_answer" in a.lower()
            scores["no_answer"] += bad
            scores["tps_sum"] += tps
            scores["ttft_sum"] += ttft
            scores["n"] += 1
            print(f"[{cat}] {q} -> tps={tps} ttft={ttft} no_answer={bad} :: {a[:140]!r}", flush=True)
            results["rows"].append({"cat": cat, "q": q, "a": a, "tps": tps, "ttft": ttft, "no_answer": bad})

    allrows = results["rows"]
    scores["avg_tps"] = round(sum(r.get("tps", 0) for r in allrows) / max(1, len(allrows)), 1)
    results["summary"] = scores
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    (OUT_DIR / f"{label}_eval.json").write_text(
        json.dumps(results, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    print("\n== SUMMARY ==")
    print(json.dumps(scores, ensure_ascii=False, indent=2))
    gate_math = scores["math_ok"] >= scores["math_n"] - 1
    gate_id = scores["identity_ok"] == scores["identity_n"]
    gate_na = scores["no_answer"] == 0
    print(f"GATES: math>=n-1 {gate_math} | identity all {gate_id} | no_answer==0 {gate_na}")
    print("GATE=" + ("PASS" if gate_math and gate_id and gate_na else "FAIL"))


if __name__ == "__main__":
    main()
