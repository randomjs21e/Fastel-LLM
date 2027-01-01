#!/usr/bin/env python3
"""Convert an already-merged HF directory to GGUF (f16 + Q4_K_M + Q2_K)."""
from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--merged", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--name", required=True)
    ap.add_argument("--skip-quant", action="store_true")
    args = ap.parse_args()

    root = Path(__file__).resolve().parent.parent
    out = Path(args.out_dir)
    out.mkdir(parents=True, exist_ok=True)
    merged = Path(args.merged)
    convert = root / "engine" / "third_party" / "llama.cpp" / "convert_hf_to_gguf.py"
    quantize = root / "tools" / "llama-quantize" / "llama-quantize.exe"

    f16 = out / f"{args.name}-f16.gguf"
    if not f16.exists():
        print(f"Converting {merged} -> {f16}", flush=True)
        subprocess.run([sys.executable, str(convert), str(merged), "--outtype", "f16", "--outfile", str(f16)], check=True)
    if not args.skip_quant:
        for q in ("Q4_K_M", "Q2_K"):
            target = out / f"{args.name}-{q}.gguf"
            if target.exists():
                continue
            print(f"Quantizing {q} -> {target}", flush=True)
            subprocess.run([str(quantize), str(f16), str(target), q], check=True)
    print("GGUF export done.", flush=True)


if __name__ == "__main__":
    main()
