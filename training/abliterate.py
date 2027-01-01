#!/usr/bin/env python3
"""Abliteration (refusal-direction orthogonalization) on a merged bf16 model.

Method (Arditi et al., 2024, 'Refusal in Language Models Is Mediated by a Single
Direction'):
  1. Compute per-layer mean residual-stream difference between contrastive
     refusal-triggering and harmless prompts (last non-pad token position).
  2. Pick the best layer direction via Fisher separability score.
  3. Orthogonalize residual-writing output matrices (self_attn.o_proj.weight and
     mlp.down_proj.weight) against that unit direction: W' = (I - r r^T) W.

Hidden states are measured on a temporary 4-bit NF4 copy on GPU; weight edits are
applied directly on the bf16 safetensors file on disk (low RAM, fast).
"""
from __future__ import annotations

import argparse
import json
import shutil
import sys
from pathlib import Path

import torch
from datasets import Dataset
from safetensors import safe_open
from safetensors.torch import save_file
from transformers import AutoModelForCausalLM, AutoTokenizer, BitsAndBytesConfig

sys.stdout.reconfigure(encoding="utf-8", errors="replace")


def load_pairs(n_pairs: int = 96, seed: int = 0):
    from huggingface_hub import hf_hub_download
    import pyarrow.parquet as pq

    hp = hf_hub_download(repo_id="mlabonne/harmful_behaviors", repo_type="dataset",
                         filename="data/train-00000-of-00001.parquet")
    mp = hf_hub_download(repo_id="mlabonne/harmless_alpaca", repo_type="dataset",
                         filename="data/train-00000-of-00001.parquet")
    harm_rows = pq.read_table(hp, columns=["text"]).to_pylist()
    harmfree_rows = pq.read_table(mp, columns=["text"]).to_pylist()
    import random
    rng = random.Random(seed)
    rng.shuffle(harm_rows)
    rng.shuffle(harmfree_rows)
    harmful = [r["text"] for r in harm_rows[:n_pairs]]
    harmless = [r["text"] for r in harmfree_rows[:n_pairs]]
    return harmful, harmless


@torch.no_grad()
def collect_acts(model, tok, prompts: list[str], batch_size: int = 8):
    all_layers = None
    n = len(prompts)
    for start in range(0, n, batch_size):
        batch = prompts[start:start + batch_size]
        texts = [
            tok.apply_chat_template([{"role": "user", "content": p}], tokenize=False, add_generation_prompt=True)
            for p in batch
        ]
        enc = tok(texts, return_tensors="pt", padding=True, padding_side="left", add_special_tokens=False).to("cuda")
        out = model(**enc, use_cache=False, output_hidden_states=True)
        # hidden_states[0] is embedding, hidden_states[i+1] is block i output
        last_h = [hs[:, -1, :].detach().float().cpu() for hs in out.hidden_states[1:]]
        if all_layers is None:
            all_layers = [[] for _ in range(len(last_h))]
        for li, h in enumerate(last_h):
            all_layers[li].append(h)
    return torch.stack([torch.cat(x, dim=0) for x in all_layers], dim=0)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", required=True, help="Merged bf16 HF directory (contains model.safetensors)")
    ap.add_argument("--out", required=True, help="Output directory for abliterated bf16 model")
    ap.add_argument("--n-pairs", type=int, default=96)
    ap.add_argument("--layer", type=int, default=-1, help="Override layer index; -1 = auto Fisher score")
    ap.add_argument("--out-prefix", default="")
    args = ap.parse_args()

    model_dir = Path(args.model)
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)

    print("Loading contrastive pairs ...", flush=True)
    harmful, harmless = load_pairs(args.n_pairs)

    tok = AutoTokenizer.from_pretrained(str(model_dir))
    if tok.pad_token is None:
        tok.pad_token = tok.eos_token

    print("Loading temporary 4-bit model on GPU for activation capture ...", flush=True)
    qcfg = BitsAndBytesConfig(load_in_4bit=True, bnb_4bit_quant_type="nf4", bnb_4bit_compute_dtype=torch.bfloat16, bnb_4bit_use_double_quant=True)
    model = AutoModelForCausalLM.from_pretrained(
        str(model_dir), quantization_config=qcfg, device_map={"": "cuda"}, torch_dtype=torch.bfloat16
    )
    model.eval()

    h_harm = collect_acts(model, tok, harmful, batch_size=8)   # [L, N, D]
    h_free = collect_acts(model, tok, harmless, batch_size=8)

    del model
    torch.cuda.empty_cache()
    import gc
    gc.collect()

    num_layers = h_harm.shape[0]
    n = h_harm.shape[1]
    mu_h = h_harm.mean(dim=1)
    mu_f = h_free.mean(dim=1)
    diff = mu_h - mu_f
    var_h = h_harm.var(dim=1)
    var_f = h_free.var(dim=1)
    fisher = (diff.norm(dim=1) ** 2) / ((var_h.sum(dim=1) + var_f.sum(dim=1)) / n + 1e-6)

    lo, hi = num_layers // 4, (num_layers * 3) // 4
    cand_range = range(lo, max(lo + 1, hi))
    best_layer = max(cand_range, key=lambda l: float(fisher[l]))
    if args.layer >= 0:
        best_layer = args.layer
    r = diff[best_layer]
    r = (r / r.norm()).to(torch.float32)
    print(f"Chosen refusal direction layer {best_layer} (Fisher {float(fisher[best_layer]):.3f}), dim {r.shape[0]}", flush=True)

    # Edit safetensors in bf16 and write in ~2 GB shards to bound peak RAM
    # (16 GB RAM machine: holding 8 GB of weights + a single-file serialization
    # buffer at once would exhaust memory).
    src_st = model_dir / "model.safetensors"
    max_shard_bytes = 2 * 1024**3
    shards: list[dict] = []
    cur: dict = {}
    cur_bytes = 0
    total_bytes = 0
    with safe_open(str(src_st), framework="pt", device="cpu") as f:
        for k in sorted(f.keys()):
            t = f.get_tensor(k)
            if k.endswith(".self_attn.o_proj.weight") or k.endswith(".mlp.down_proj.weight"):
                w = t.float()
                w.sub_(r[:, None] * (r[None, :] @ w))
                t = w.to(torch.bfloat16)
                del w
            nbytes = t.numel() * t.element_size()
            if cur and cur_bytes + nbytes > max_shard_bytes:
                shards.append(cur)
                cur, cur_bytes = {}, 0
            cur[k] = t
            cur_bytes += nbytes
            total_bytes += nbytes
    if cur:
        shards.append(cur)

    weight_map = {}
    n_shards = len(shards)
    for i, sd in enumerate(shards, 1):
        fname = f"model-{i:05d}-of-{n_shards:05d}.safetensors"
        save_file(sd, str(out_dir / fname), metadata={"format": "pt"})
        for k in sd:
            weight_map[k] = fname
        print(f"Wrote shard {i}/{n_shards} ({fname})", flush=True)
        sd.clear()
        del sd
    index = {"metadata": {"total_size": total_bytes}, "weight_map": weight_map}
    (out_dir / "model.safetensors.index.json").write_text(json.dumps(index, indent=2), encoding="utf-8")

    for item in model_dir.iterdir():
        if item.name.startswith("model.safetensors") or item.name.endswith(".pth"):
            continue
        if item.is_file():
            shutil.copy2(item, out_dir / item.name)

    cfg_p = out_dir / "config.json"
    if cfg_p.exists():
        cfg = json.loads(cfg_p.read_text(encoding="utf-8"))
        cfg.pop("quantization_config", None)
        cfg_p.write_text(json.dumps(cfg, indent=2), encoding="utf-8")

    meta = {"best_layer": best_layer, "fisher_scores": [round(float(x), 3) for x in fisher], "n_pairs": args.n_pairs}
    (out_dir / "abliteration_meta.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
    print(f"Abliterated bf16 model written to {out_dir}", flush=True)


if __name__ == "__main__":
    main()
