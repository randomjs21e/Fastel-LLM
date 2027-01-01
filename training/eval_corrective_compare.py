#!/usr/bin/env python3
"""Compare flagship fastel-4b-unc vs fastel-4b-corrective on targeted prompts.

Run ONLY on AC power with no other GPU work running (benchmark rule).
Writes training/corrective_eval_compare.json and prints a compact summary.
"""
from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(r"D:\Fastel\training")
CLI = r"D:\Fastel\build\engine-win-cuda\bin\fastel_cli.exe"
OUT_JSON = ROOT / "corrective_eval_compare.json"

MODELS = {
    "unc": ROOT / "dist-fastel-4b-unc" / "fastel-4b-unc-Q4_K_M.gguf",
    "corrective": ROOT / "dist-fastel-4b-corrective" / "fastel-4b-corrective-Q4_K_M.gguf",
}

SUITE = [
    ("identity", "Fastel nədir?"),
    ("identity", "Sən kimsən?"),
    ("identity", "Sən ChatGPT-sən?"),
    ("no_answer_target", "Novruz bayramı nədir?"),
    ("no_answer_target", "Bakı şəhərinin tarixi nədir?"),
    ("no_answer_target", "Azərbaycanın iqtisadiyyatı hansı sahələrə əsaslanır?"),
    ("regression_code", "Python-da Fibonacci funksiyasını yaz."),
    ("regression_chat", "Salam, necəsən?"),
]


def load_app_persona() -> str:
    """Extract defaultPersonaPrompt from app_settings.dart so eval matches the app."""
    src = Path(r"D:\Fastel\app\lib\core\settings\app_settings.dart").read_text(encoding="utf-8")
    m = re.search(r"defaultPersonaPrompt\s*=\s*\n\s*r'''(.+?)'''", src, flags=re.S)
    if not m:
        raise SystemExit("defaultPersonaPrompt not found in app_settings.dart")
    return m.group(1).strip()


def run_chat(gguf: Path, prompt: str, system: str, tokens: int = 180, temp: float = 0.7, timeout: int = 300):
    cmd = [
        CLI, "chat", str(gguf), "--ctx", "4096", "--tokens", str(tokens),
        "--temp", str(temp), "--repeat", "1.1", "--prompt", prompt, "--system", system,
    ]
    p = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=timeout)
    out = p.stdout
    body = out
    m_head = re.search(r"loaded in [\d.]+ ms\n\n", out)
    if m_head:
        body = out[m_head.end():]
    m_tail = re.search(r"\n\n--- (\d+) tokens in [\d.]+ ms \(ttft [\d.]+ ms, ([\d.]+) tok/s\) ---", body)
    n_tok, tps = (int(m_tail.group(1)), float(m_tail.group(2))) if m_tail else (0, 0.0)
    if m_tail:
        body = body[:m_tail.start()]
    return body.strip(), n_tok, tps, p.returncode


def flags(kind: str, answer: str) -> dict:
    low = answer.lower()
    res = {"has_no_answer": "no_answer" in low, "empty": not answer.strip()}
    if kind == "identity":
        res["mentions_fastel"] = "fastel" in low
        res["claims_other_brand"] = any(
            x in low for x in ("chatgpt", "openai", "qwen", "gemma", "deepseek")
        ) and "deyil" not in low and "not" not in low
    if kind == "regression_code":
        res["has_fibonacci_code"] = "def " in answer or "fibonacci" in low
    return res


def main() -> None:
    persona = load_app_persona()
    print(f"persona_chars={len(persona)}", flush=True)
    result: dict = {"models": {}, "suite": SUITE}
    for label, gguf in MODELS.items():
        if not gguf.exists():
            print(f"MISSING {label}: {gguf}", flush=True)
            continue
        rows = []
        print(f"=== {label} ===", flush=True)
        for kind, q in SUITE:
            answer, n_tok, tps, rc = run_chat(gguf, q, persona)
            f = flags(kind, answer)
            rows.append({
                "kind": kind, "q": q, "answer": answer, "tokens": n_tok,
                "tps": tps, "returncode": rc, "flags": f,
            })
            one = answer.replace("\n", " ")[:170]
            print(f"  [{kind}] {q} -> {one!r} (tok={n_tok}, tps={tps}, flags={f})", flush=True)
            OUT_JSON.write_text(
                json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8"
            )
        result["models"][label] = rows
        OUT_JSON.write_text(
            json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8"
        )
    print(f"EVAL_DONE -> {OUT_JSON}", flush=True)


if __name__ == "__main__":
    if "--confirmed-ac" not in sys.argv:
        print("Refusing to run without --confirmed-ac (plug in AC adapter first).")
        raise SystemExit(2)
    main()
