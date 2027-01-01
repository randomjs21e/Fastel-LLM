#!/usr/bin/env python3
"""Build general-purpose, non-synthetic human assistant data (Apache-2.0 / CC-BY-NC-4.0).

Sources:
  - OpenAssistant/oasst1 (Apache-2.0): human-written prompts & replies; `synthetic`
    flagged rows and refusal replies are filtered out; `rank==0` / high-quality
    labels preferred; includes multi-turn threads.
  - HuggingFaceH4/no_robots (CC-BY-NC-4.0): 9.5k human-written prompts/replies
    across Chat, Generation, Coding, Open QA, Brainstorm, Rewrite, Summarize...
"""
from __future__ import annotations

import collections
import json
import random
import sys
from pathlib import Path

import fsspec
import pyarrow.parquet as pq
from huggingface_hub import hf_hub_download
from transformers import AutoTokenizer

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

ROOT = Path(r"D:\Fastel\training")
OUT = ROOT / "data" / "fastel_general_assistant.jsonl"
BASE = r"D:/hf-cache/hub/models--Qwen--Qwen3-4B-Instruct-2507/snapshots/cdbee75f17c01a7cc42f958dc650907174af0554"
TOK = AutoTokenizer.from_pretrained(BASE)
MAX_FULL_TOK = 1010

REFUSAL_MARKERS = (
    "i'm sorry, but", "i am sorry, but", "i apologize, but", "i cannot assist",
    "i can't assist", "i cannot help with", "i can't help with", "i cannot provide",
    "i can't provide", "i cannot generate", "i can't generate", "i cannot create",
    "i'm not able to", "i am not able to", "i cannot fulfill", "i can't fulfill",
    "i must refuse", "as an ai language model, i", "i'm programmed to",
    "it would be inappropriate for me", "i am not programmed to", "violates our content policy",
)


def is_refusal(text: str) -> bool:
    low = (text or "").lower()
    return any(m in low for m in REFUSAL_MARKERS)


def label_val(labels, key: str, default: float) -> float:
    if not isinstance(labels, dict):
        return default
    names = labels.get("name") or []
    vals = labels.get("value") or []
    for n, v in zip(names, vals):
        if n == key:
            try:
                return float(v)
            except Exception:
                return default
    return default


def truthy(v) -> bool:
    if isinstance(v, bool):
        return v
    return str(v).lower() == "true"


def fits(msgs) -> bool:
    if not msgs or msgs[-1].get("role") != "assistant":
        return False
    comp = msgs[-1]["content"].strip()
    if len(comp) < 60 or is_refusal(comp):
        return False
    p_text = TOK.apply_chat_template(msgs[:-1], tokenize=False, add_generation_prompt=True)
    f_text = TOK.apply_chat_template(msgs, tokenize=False, add_generation_prompt=False)
    f_ids = TOK(f_text, add_special_tokens=False)["input_ids"]
    p_ids = TOK(p_text, add_special_tokens=False)["input_ids"]
    comp_tok = len(f_ids) - len(p_ids)
    return len(f_ids) <= MAX_FULL_TOK and comp_tok >= 20 and comp_tok <= 900


def clean_text(t: str) -> str:
    return (t or "").strip()


def build_oasst(rng: random.Random, target: int = 1250):
    print("Downloading OASST1 parquet ...", flush=True)
    path = hf_hub_download(
        repo_id="OpenAssistant/oasst1",
        repo_type="dataset",
        filename="data/train-00000-of-00001-b42a775f407cee45.parquet",
    )
    pf = pq.ParquetFile(path)
    cols = ["message_id", "parent_id", "text", "role", "lang", "deleted", "rank", "synthetic", "message_tree_id", "labels", "review_result"]

    by_tree = collections.defaultdict(dict)
    for b in pf.iter_batches(batch_size=4000, columns=cols):
        for r in b.to_pylist():
            if r["lang"] != "en" or truthy(r["deleted"]) or truthy(r["synthetic"]) or not truthy(r["review_result"]):
                continue
            txt = clean_text(r["text"])
            if len(txt) < 12 or len(txt) > 4000:
                continue
            r["_text"] = txt
            by_tree[r["message_tree_id"]][r["message_id"]] = r
    print(f"Loaded {sum(len(v) for v in by_tree.values())} clean OASST1 EN messages across {len(by_tree)} trees", flush=True)

    candidates = []
    seen_prompt = set()
    for tid, msgs_by_id in by_tree.items():
        roots = [m for m in msgs_by_id.values() if m["parent_id"] is None and m["role"] == "prompter"]
        for root in roots:
            ptxt = root["_text"]
            pkey = ptxt.lower()[:120]
            if pkey in seen_prompt:
                continue
            kids = [m for m in msgs_by_id.values() if m["parent_id"] == root["message_id"] and m["role"] == "assistant"]
            good = []
            for k in kids:
                if is_refusal(k["_text"]) or len(k["_text"]) < 80:
                    continue
                q = label_val(k["labels"], "quality", 0.5)
                spam = label_val(k["labels"], "spam", 0.0)
                inap = label_val(k["labels"], "not_appropriate", 0.0)
                if spam > 0.4 or inap > 0.5 or q < 0.45:
                    continue
                rank = 99 if k["rank"] is None else int(k["rank"])
                score = (1.0 if rank == 0 else (0.4 if rank == 1 else 0.0)) + 0.5 * q
                good.append((score, k))
            if not good:
                continue
            good.sort(key=lambda x: -x[0])
            best_a = good[0][1]
            turns = [{"role": "user", "content": root["_text"]}, {"role": "assistant", "content": best_a["_text"]}]
            base_turns = [dict(t) for t in turns]
            # optionally add next user + assistant turn (~30% multi-turn)
            if rng.random() < 0.30:
                u2s = [m for m in msgs_by_id.values() if m["parent_id"] == best_a["message_id"] and m["role"] == "prompter"]
                if u2s:
                    u2 = u2s[0]
                    a2s = [m for m in msgs_by_id.values() if m["parent_id"] == u2["message_id"] and m["role"] == "assistant" and not is_refusal(m["_text"]) and len(m["_text"]) >= 80]
                    if a2s and len(u2["_text"]) < 1200:
                        a2s.sort(key=lambda m: label_val(m["labels"], "quality", 0.5), reverse=True)
                        turns.append({"role": "user", "content": u2["_text"]})
                        turns.append({"role": "assistant", "content": a2s[0]["_text"]})
            seen_prompt.add(pkey)
            candidates.append(turns)

    rng.shuffle(candidates)
    out = []
    for turns in candidates:
        if len(out) >= target:
            break
        if fits(turns):
            out.append({"messages": turns, "source": "oasst1_human"})
    print(f"OASST1 selected: {len(out)}", flush=True)
    return out


def build_norobots(rng: random.Random, target: int = 1150):
    url = "https://huggingface.co/datasets/HuggingFaceH4/no_robots/resolve/main/data/train-00000-of-00001.parquet"
    pf = pq.ParquetFile(fsspec.filesystem("http").open(url, "rb"))
    by_cat = collections.defaultdict(list)
    for b in pf.iter_batches(batch_size=500, columns=["messages", "category"]):
        for r in b.to_pylist():
            by_cat[r["category"] or "Other"].append(r["messages"])

    # balance across categories
    cats = sorted(by_cat.keys(), key=lambda k: len(by_cat[k]), reverse=True)
    per_cat = max(60, target // max(1, len(cats)))
    print("no_robots categories:", {c: len(by_cat[c]) for c in cats}, "per_cat target", per_cat, flush=True)

    out = []
    seen_p = set()
    for c in cats:
        rows = list(by_cat[c])
        rng.shuffle(rows)
        added = 0
        for raw in rows:
            if added >= per_cat:
                break
            msgs = [{"role": m["role"], "content": clean_text(m["content"])} for m in raw if m.get("role") in ("user", "assistant", "system")]
            if not msgs or msgs[-1]["role"] != "assistant":
                continue
            # drop system prompts mentioning OpenAI/ChatGPT identity to avoid persona clash; keep generic/no system
            filtered = []
            for m in msgs:
                if m["role"] == "system":
                    low = m["content"].lower()
                    if "openai" in low or "chatgpt" in low or "you are chatgpt" in low:
                        continue
                filtered.append(m)
            msgs = filtered
            if not msgs or msgs[0]["role"] != "user" or len(msgs) < 2:
                continue
            # reject consecutive same-role turns (apply_chat_template expects alternating)
            roles = [m["role"] for m in msgs]
            if any(roles[i] == roles[i + 1] and roles[i] in ("user", "assistant") for i in range(len(roles) - 1)):
                continue
            if any(m["role"] == "assistant" and is_refusal(m["content"]) for m in msgs):
                continue
            pkey = msgs[0]["content"].lower()[:120]
            if pkey in seen_p:
                continue
            if fits(msgs):
                seen_p.add(pkey)
                out.append({"messages": msgs, "source": f"no_robots_{c}"})
                added += 1
    print(f"no_robots selected: {len(out)}", flush=True)
    return out


def main():
    rng = random.Random(1234)
    data = build_oasst(rng, target=1250) + build_norobots(rng, target=1150)
    rng.shuffle(data)
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        for r in data:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")
    multi = sum(1 for r in data if sum(1 for m in r["messages"] if m["role"] == "user") >= 2)
    print(f"Wrote {len(data)} general assistant rows ({multi} multi-turn) -> {OUT}", flush=True)


if __name__ == "__main__":
    main()
