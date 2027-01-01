#!/usr/bin/env python3
"""Merge the FastLLM LoRA adapter and export GGUF files for the app.

The training adapter is a standard PEFT adapter. We merge it into a bf16 copy
of the base model (CPU/GPU split so an 8 GB laptop can do it), then convert to
GGUF with the llama.cpp checkout that ships with the engine.
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path

import torch
from peft import PeftModel
from safetensors.torch import save_file
from transformers import (
    AutoConfig,
    AutoModelForCausalLM,
    AutoModelForImageTextToText,
    AutoTokenizer,
)

ROOT = Path(__file__).resolve().parent
LLAMA_DIR = ROOT.parent / "engine" / "third_party" / "llama.cpp"


def parse_args() -> argparse.Namespace:
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", default="unsloth/gemma-3-4b-it")
    ap.add_argument("--adapter", default="checkpoints/fastellm-2.3-lora")
    ap.add_argument("--out", default="dist")
    ap.add_argument("--name", default="fastel-4b-az", help="GGUF file name prefix")
    default_q = ROOT.parent / "tools" / "llama-quantize" / "llama-quantize.exe"
    ap.add_argument("--quantize", default=str(default_q) if default_q.exists() else "",
                    help="optional llama-quantize.exe")
    ap.add_argument("--quants", default="Q4_K_M,Q2_K",
                    help="comma-separated quants to build (default: Q4_K_M,Q2_K)")
    return ap.parse_args()


def main() -> None:
    args = parse_args()
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    merged = out / "merged"
    config = AutoConfig.from_pretrained(args.base)
    arch = (config.architectures or [""])[0]

    st_file = merged / "model.safetensors"
    if (merged / "config.json").exists() and st_file.exists() and st_file.stat().st_size > 7_000_000_000:
        print(f"Using existing merged weights in {merged}")
    else:
        model_cls = (
            AutoModelForCausalLM
            if "ConditionalGeneration" not in arch
            else AutoModelForImageTextToText
        )
        print("Loading bf16 base (CPU merge) ...")
        base = model_cls.from_pretrained(
            args.base,
            torch_dtype=torch.bfloat16,
            device_map={"": "cpu"},
            low_cpu_mem_usage=True,
        )
        print(f"Attaching adapter {args.adapter} ...")
        model = PeftModel.from_pretrained(base, args.adapter)
        print("Merging ...")
        model = model.merge_and_unload()
        state = {}
        seen_ptrs = set()
        for key, value in model.state_dict().items():
            v = value.detach().to("cpu").contiguous()
            ptr = (v.data_ptr(), v.numel())
            if ptr in seen_ptrs:
                v = v.clone()
            else:
                seen_ptrs.add(ptr)
            state[key] = v
        merged.mkdir(parents=True, exist_ok=True)
        tmp_file = merged / "model.safetensors.tmp"
        if tmp_file.exists():
            tmp_file.unlink()
        save_file(state, str(tmp_file))
        import os
        os.replace(tmp_file, st_file)
        model.config.save_pretrained(merged)
        tokenizer = AutoTokenizer.from_pretrained(args.adapter)
        tokenizer.save_pretrained(merged)
        if hasattr(model, "generation_config"):
            model.generation_config.save_pretrained(merged)
        del state, model, base
        torch.cuda.empty_cache()
        print(f"Merged weights written to {merged}")

    # The merged state dict is bf16; the base config still claims bitsandbytes
    # 4-bit, which makes llama.cpp try to dequantize it. Drop that block.
    config_path = merged / "config.json"
    if config_path.exists():
        data = json.loads(config_path.read_text(encoding="utf-8"))
        if "quantization_config" in data:
            data.pop("quantization_config")
            config_path.write_text(
                json.dumps(data, indent=2), encoding="utf-8"
            )
            print("Removed stale quantization_config from merged config")

    if "gemma" in arch.lower():
        fix = ROOT / "fix_tokenizer.py"
        if fix.exists():
            subprocess.run([sys.executable, str(fix), str(merged)], check=True)

    f16 = out / f"{args.name}-f16.gguf"
    convert = LLAMA_DIR / "convert_hf_to_gguf.py"
    if not convert.exists():
        raise SystemExit(
            f"Missing {convert}. Run: git submodule update --init --recursive"
        )
    if not f16.exists():
        print("Converting to GGUF (f16) ...")
        subprocess.run(
            [
                sys.executable,
                str(convert),
                str(merged),
                "--outtype",
                "f16",
                "--outfile",
                str(f16),
            ],
            check=True,
        )

    if args.quantize:
        for quant in [q.strip() for q in args.quants.split(",") if q.strip()]:
            target = out / f"{args.name}-{quant}.gguf"
            if target.exists():
                continue
            print(f"Quantising {quant} -> {target}")
            subprocess.run(
                [args.quantize, str(f16), str(target), quant],
                check=True,
            )

    print("\nDone. Copy the Q4_K_M/Q2_K files into %APPDATA%\\Fastel\\models\\")


if __name__ == "__main__":
    main()
