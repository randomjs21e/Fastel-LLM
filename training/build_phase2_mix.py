#!/usr/bin/env python3
"""Build Phase-2 mix: general assistant (non-refusal) + AZ/identity replay."""
from __future__ import annotations

import json
import random
import sys
from pathlib import Path

from transformers import AutoTokenizer

sys.path.insert(0, str(Path(__file__).resolve().parent))
from verify_web_and_unc import is_refusal_output

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

ROOT = Path(r"D:\Fastel\training")
BASE = r"D:/hf-cache/hub/models--Qwen--Qwen3-4B-Instruct-2507/snapshots/cdbee75f17c01a7cc42f958dc650907174af0554"
OUT = ROOT / "data" / "fastel_phase2_mix.jsonl"


def main():
    tok = AutoTokenizer.from_pretrained(BASE)
    rng = random.Random(42)

    general_raw = [json.loads(l) for l in (ROOT / "data/fastel_general_assistant.jsonl").read_text(encoding="utf-8").splitlines() if l.strip()]
    general_clean = []
    ref_dropped = 0
    for r in general_raw:
        asst = [m["content"] for m in r["messages"] if m["role"] == "assistant"]
        if any(is_refusal_output(a) for a in asst):
            ref_dropped += 1
            continue
        full = tok.apply_chat_template(r["messages"], tokenize=False, add_generation_prompt=False)
        ids = tok(full, add_special_tokens=False)["input_ids"]
        if len(ids) > 1010:
            continue
        general_clean.append({"messages": r["messages"], "source": "general_clean"})

    az_raw = [json.loads(l) for l in (ROOT / "data/fastel_az_sft.jsonl").read_text(encoding="utf-8").splitlines() if l.strip()]
    ident, multit, qa = [], [], []
    for r in az_raw:
        u = " ".join(m["content"] for m in r["messages"] if m["role"] == "user").lower()
        a = " ".join(m["content"] for m in r["messages"] if m["role"] == "assistant").lower()
        is_id = ("fastel" in a and any(k in u for k in ("kim", "sən", "who are you", "fastel", "hansı", "düzəld"))) or len(r["messages"]) == 2 and "fastel" in a[:120] and len(a) < 350
        full = tok.apply_chat_template(r["messages"], tokenize=False, add_generation_prompt=False)
        if len(tok(full, add_special_tokens=False)["input_ids"]) > 1010:
            continue
        item = {"messages": r["messages"], "source": "az_replay"}
        if is_id:
            ident.append(item)
        elif len(r["messages"]) > 2:
            multit.append(item)
        else:
            qa.append(item)
    rng.shuffle(ident)
    rng.shuffle(multit)
    rng.shuffle(qa)
    replay = ident[:110] + multit[:160] + qa[:230]

    mix = general_clean + replay
    rng.shuffle(mix)
    OUT.write_text("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in mix), encoding="utf-8")
    print(f"general kept={len(general_clean)} (refusal-dropped={ref_dropped}), replay: id={min(110,len(ident))} mt={min(160,len(multit))} qa={min(230,len(qa))}")
    print(f"Total mix = {len(mix)} -> {OUT}")


if __name__ == "__main__":
    main()
