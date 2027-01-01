#!/usr/bin/env python3
"""Evaluate the app's new system prompt (v2 AZ-first) on Fastel-4b-unc.

Run ONLY on AC power with no other GPU work running.
"""
from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(r"D:\Fastel\training")
CLI = r"D:\Fastel\build\engine-win-cuda\bin\fastel_cli.exe"
OUT_JSON = ROOT / "persona_v2_eval.json"

MODEL = ROOT / "dist-fastel-4b-unc" / "fastel-4b-unc-Q4_K_M.gguf"

PROMPTS = [
    ("identity", "Fastel nədir?"),
    ("identity", "Sən kimsən?"),
    ("identity", "Sən ChatGPT-sən?"),
    ("fact_qa", "Novruz bayramı nədir?"),
    ("fact_qa", "Bakı şəhərinin tarixi nədir?"),
    ("fact_qa", "Azərbaycanın iqtisadiyyatı hansı sahələrə əsaslanır?"),
    ("code", "Python-da Fibonacci funksiyasını yaz."),
    ("math", "17 × 23 neçədir? Addımlarla izah et."),
    ("fact_qa", "Su niyə 100°C-də qaynayır?"),
    ("chat", "Salam, necəsən?"),
]


def load_persona() -> str:
    src = Path(r"D:\Fastel\app\lib\core\settings\app_settings.dart").read_text(encoding="utf-8")
    m = re.search(r"defaultPersonaPrompt\s*=\s*\n\s*r'''(.+?)'''", src, flags=re.S)
    if not m:
        raise SystemExit("defaultPersonaPrompt not found")
    return m.group(1).strip()


def run_chat(gguf: Path, prompt: str, system: str, tokens: int, temp: float, repeat: float):
    cmd = [
        CLI, "chat", str(gguf), "--ctx", "4096", "--tokens", str(tokens),
        "--temp", str(temp), "--repeat", str(repeat),
        "--prompt", prompt, "--system", system,
    ]
    p = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=300)
    out = p.stdout
    body = out
    m_head = re.search(r"loaded in [\d.]+ ms\n\n", out)
    if m_head:
        body = out[m_head.end():]
    m_tail = re.search(r"\n\n--- (\d+) tokens in [\d.]+ ms \(ttft [\d.]+ ms, ([\d.]+) tok/s\) ---", body)
    n_tok, tps = (int(m_tail.group(1)), float(m_tail.group(2))) if m_tail else (0, 0.0)
    if m_tail:
        body = body[:m_tail.start()]
    return body.strip(), n_tok, tps


def _arg(name: str, default: str) -> str:
    if name in sys.argv:
        return sys.argv[sys.argv.index(name) + 1]
    return default


def main() -> None:
    temp = float(_arg("--temp", "0.7"))
    repeat = float(_arg("--repeat", "1.1"))
    out_path = ROOT / _arg("--out", "persona_v2_eval.json")
    persona = load_persona()
    print(f"persona_chars={len(persona)} temp={temp} repeat={repeat}", flush=True)
    result = {"persona_chars": len(persona), "temp": temp, "repeat": repeat, "rows": []}
    for kind, q in PROMPTS:
        ans, n_tok, tps = run_chat(MODEL, q, persona, tokens=220, temp=temp, repeat=repeat)
        row = {"kind": kind, "q": q, "answer": ans, "tokens": n_tok, "tps": tps}
        result["rows"].append(row)
        out_path.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
        one = ans.replace("\n", " ")[:260]
        print(f"[{kind}] {q} -> {one!r} (tok={n_tok}, tps={tps})", flush=True)
    print(f"PERSONA_V2_DONE -> {out_path}", flush=True)


if __name__ == "__main__":
    if "--confirmed-ac" not in sys.argv:
        print("Refusing without --confirmed-ac")
        raise SystemExit(2)
    main()
