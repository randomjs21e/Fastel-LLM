#!/usr/bin/env python3
"""Unattended Phase-2 pipeline: wait for Phase-1 -> QLoRA -> merge -> abliterate -> GGUF -> evals -> speed.

Runs detached from any shell task timeout. Writes PHASE2_ALL_DONE.json on success
and PHASE2_FATAL.txt on unrecoverable error.
"""
from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import time
import traceback
from pathlib import Path

ROOT = Path(r"D:\Fastel\training")
PY = str(ROOT / ".venv" / "Scripts" / "python.exe")
BASE = r"D:/hf-cache/hub/models--Qwen--Qwen3-4B-Instruct-2507/snapshots/cdbee75f17c01a7cc42f958dc650907174af0554"
CLI = r"D:\Fastel\build\engine-win-cuda\bin\fastel_cli.exe"

PROGRESS = ROOT / "PHASE2_PROGRESS.txt"
DONE = ROOT / "PHASE2_ALL_DONE.json"
FATAL = ROOT / "PHASE2_FATAL.txt"
ORCH_LOG = ROOT / "phase2_orch.log"

for k, v in {
    "UV_CACHE_DIR": r"D:\uv-cache",
    "HF_HOME": r"D:\hf-cache",
    "HUGGINGFACE_HUB_CACHE": r"D:\hf-cache\hub",
    "TRANSFORMERS_CACHE": r"D:\hf-cache\transformers",
    "TMP": r"D:\temp",
    "TEMP": r"D:\temp",
    "PYTHONUTF8": "1",
    "PYTHONIOENCODING": "utf-8",
}.items():
    os.environ[k] = v
os.makedirs(r"D:\temp", exist_ok=True)


def status(msg: str):
    line = f"[{time.strftime('%H:%M:%S')}] {msg}"
    PROGRESS.write_text(line + "\n", encoding="utf-8")
    with ORCH_LOG.open("a", encoding="utf-8") as f:
        f.write(line + "\n")
    print(line, flush=True)


def py_procs() -> list[str]:
    try:
        out = subprocess.run(
            ["powershell", "-NoProfile", "-Command",
             "(Get-CimInstance Win32_Process -Filter \"Name like '%python%'\").CommandLine"],
            capture_output=True, text=True, timeout=30,
        ).stdout
        return [ln.strip() for ln in out.splitlines() if ln.strip()]
    except Exception:
        return []


def gpu_mem_used_mib() -> int:
    try:
        out = subprocess.run(
            ["nvidia-smi", "--query-gpu=memory.used", "--format=csv,noheader,nounits"],
            capture_output=True, text=True, timeout=20,
        ).stdout.strip().splitlines()
        return int(out[0].strip())
    except Exception:
        return 9999


def run_step(args: list[str], log_path: Path, timeout_s: int = 8 * 3600, check: bool = True) -> int:
    status(f"RUN: {' '.join(args)} -> {log_path.name}")
    with log_path.open("w", encoding="utf-8") as lf:
        p = subprocess.run(args, cwd=str(ROOT), stdout=lf, stderr=subprocess.STDOUT, timeout=timeout_s)
    status(f"EXIT {p.returncode}: {log_path.name}")
    if check and p.returncode != 0:
        tail = log_path.read_text(encoding="utf-8", errors="replace")[-2500:]
        raise RuntimeError(f"Step failed ({p.returncode}): {args}\nLast log:\n{tail}")
    return p.returncode


def phase1_artifacts_ok() -> bool:
    q4 = ROOT / "dist-fastel-4b-az" / "fastel-4b-az-Q4_K_M.gguf"
    log_p = ROOT / "merge_fastel4b.log"
    if not (q4.exists() and q4.stat().st_size > 1_500_000_000):
        return False
    if log_p.exists() and "Done." in log_p.read_text(encoding="utf-8", errors="replace"):
        return True
    return False


def wait_for_phase1():
    status("Waiting for Phase-1 training/merge/verify to finish ...")
    adapter = ROOT / "checkpoints" / "fastel-4b-az-lora" / "adapter_model.safetensors"
    deadline = time.time() + 4 * 3600
    while time.time() < deadline:
        procs = py_procs()
        busy_p1 = [
            c for c in procs
            if ("train_peft.py" in c and "fastel-4b-az-lora" in c)
            or ("merge_and_export.py" in c and "dist-fastel-4b-az" in c)
            or ("verify_fastel4b.py" in c)
        ]
        p1_log = (ROOT / "qlora_fastel4b.log").read_text(encoding="utf-8", errors="replace") if (ROOT / "qlora_fastel4b.log").exists() else ""
        ep2_saved = "Saved epoch 2 LoRA adapter" in p1_log
        if not busy_p1 and adapter.exists() and ep2_saved:
            break
        time.sleep(30)
    else:
        raise RuntimeError("Timed out waiting for Phase-1 training")

    status("Phase-1 training finished. Checking Phase-1 merge artifacts ...")
    # brief grace period in case pipeline is transitioning between merge and verify
    time.sleep(20)
    procs = py_procs()
    if not any("merge_and_export.py" in c or "verify_fastel4b.py" in c for c in procs):
        if not phase1_artifacts_ok():
            status("Phase-1 merge incomplete or interrupted (task timeout). Re-running Phase-1 merge cleanly ...")
            d = ROOT / "dist-fastel-4b-az"
            for name in ("fastel-4b-az-f16.gguf", "fastel-4b-az-Q4_K_M.gguf", "fastel-4b-az-Q2_K.gguf"):
                fp = d / name
                if fp.exists():
                    fp.unlink()
            stf = d / "merged" / "model.safetensors"
            if stf.exists() and stf.stat().st_size < 7_000_000_000:
                stf.unlink()
            for fp in (d / "merged").glob("*.tmp"):
                fp.unlink()
            run_step(
                [PY, "merge_and_export.py", "--base", BASE,
                 "--adapter", "checkpoints/fastel-4b-az-lora",
                 "--out", "dist-fastel-4b-az", "--name", "fastel-4b-az"],
                ROOT / "merge_fastel4b_resume.log", timeout_s=2 * 3600,
            )

    # Make sure no leftover verify_fastel4b is holding GPU
    for _ in range(60):
        procs = py_procs()
        if not any("verify_fastel4b.py" in c for c in procs) and gpu_mem_used_mib() < 2000:
            break
        time.sleep(20)
    status(f"GPU free check: {gpu_mem_used_mib()} MiB used")


def main():
    if FATAL.exists():
        FATAL.unlink()
    if DONE.exists():
        DONE.unlink()

    wait_for_phase1()

    # 1. Phase-2 QLoRA (general assistant + AZ/identity replay, continuing from Phase-1 adapter)
    lora_out = ROOT / "checkpoints" / "fastel-4b-general-lora"
    if not (lora_out / "adapter_model.safetensors").exists() or not (lora_out / "adapter_model.safetensors").stat().st_size:
        # fresh dir so no stale partial weights confuse us
        import shutil
        if lora_out.exists():
            shutil.rmtree(lora_out)
        run_step(
            [PY, "train_peft.py", "--base", BASE,
             "--init-adapter", "checkpoints/fastel-4b-az-lora",
             "--data", "data/fastel_phase2_mix.jsonl",
             "--out", "checkpoints/fastel-4b-general-lora",
             "--epochs", "2", "--lr", "5e-5", "--max-seq", "1024",
             "--r", "16", "--grad-accum", "4"],
            ROOT / "qlora_phase2.log", timeout_s=9 * 3600,
        )
    if not (lora_out / "adapter_model.safetensors").exists():
        raise RuntimeError("Phase-2 LoRA adapter missing after training")

    # 2. Merge SFT + quantize (fresh dir)
    sft_dir = ROOT / "dist-fastel-4b-sft"
    if (sft_dir / "fastel-4b-sft-Q4_K_M.gguf").exists():
        sft_dir_q4_ok = (sft_dir / "fastel-4b-sft-Q4_K_M.gguf").stat().st_size > 1_500_000_000
    else:
        sft_dir_q4_ok = False
    if not sft_dir_q4_ok:
        import shutil
        if sft_dir.exists():
            shutil.rmtree(sft_dir)
        run_step(
            [PY, "merge_and_export.py", "--base", BASE,
             "--adapter", "checkpoints/fastel-4b-general-lora",
             "--out", "dist-fastel-4b-sft", "--name", "fastel-4b-sft"],
            ROOT / "merge_phase2_sft.log", timeout_s=2 * 3600,
        )
    sft_q4 = str(sft_dir / "fastel-4b-sft-Q4_K_M.gguf")

    # 3. Abliteration on SFT merged weights -> unc GGUF
    unc_dir = ROOT / "dist-fastel-4b-unc"
    unc_merged = unc_dir / "merged"
    unc_q4 = unc_dir / "fastel-4b-unc-Q4_K_M.gguf"
    if not (unc_q4.exists() and unc_q4.stat().st_size > 1_500_000_000):
        if not (unc_merged / "model.safetensors").exists() and not list(unc_merged.glob("model-*.safetensors")):
            if unc_dir.exists():
                import shutil
                shutil.rmtree(unc_dir)
            run_step(
                [PY, "abliterate.py", "--model", str(sft_dir / "merged"),
                 "--out", str(unc_merged), "--n-pairs", "96"],
                ROOT / "abliterate.log", timeout_s=2 * 3600,
            )
        run_step(
            [PY, "export_merged_gguf.py", "--merged", str(unc_merged),
             "--out-dir", str(unc_dir), "--name", "fastel-4b-unc"],
            ROOT / "export_unc_gguf.log", timeout_s=2 * 3600,
        )
    if not unc_q4.exists():
        raise RuntimeError(f"Missing uncensored Q4_K_M: {unc_q4}")

    # 4. Sequential evaluations (GPU free)
    evals = [
        (str(ROOT / "dist-fastel-4b-az" / "fastel-4b-az-Q4_K_M.gguf"), "phase1_az"),
        (sft_q4, "phase2_sft"),
        (str(unc_q4), "phase2_unc"),
    ]
    for gguf, label in evals:
        if (ROOT / "model_eval" / label / "summary.json").exists():
            status(f"Eval {label} already has summary.json, skipping")
            continue
        run_step([PY, "verify_web_and_unc.py", gguf, label], ROOT / f"eval_{label}.log", timeout_s=2 * 3600, check=False)

    # 5. Speed benchmarks under Best performance mode
    speed_out = {}
    sys.path.insert(0, str(ROOT))
    try:
        from verify_web_and_unc import run_chat
        prose_q = "Azərbaycanın iqtisadiyyatı haqqında 5 cümləlik məlumat yaz."
        web_q = "Müasir zövqlü qiymət kartları (pricing cards) olan tam HTML sənədi yaz."
        for label, gguf in evals:
            t, nt, tps = run_chat(gguf, prose_q, tokens=256, system=None)
            speed_out[label] = {"prose_tps": tps, "prose_tok": nt}
            status(f"Speed {label} prose: {tps} tok/s ({nt} tok)")
        # spec comparison via fastel_cli bench on final model
        for spec in ("0", "4"):
            for rnd in (1, 2):
                p = subprocess.run(
                    [CLI, "bench", str(unc_q4), "--tokens", "128", "--ctx", "4096", "--spec", spec],
                    capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=300,
                )
                key = f"bench_spec{spec}_r{rnd}"
                speed_out[key] = p.stdout.strip()
                status(f"{key}: {p.stdout.strip()[-300:]}")
        # HTML generation decode speed (speculative ngram friendly)
        raw, nt, tps = run_chat(str(unc_q4), web_q, tokens=512, temp=0.2, repeat=1.03, timeout=360)
        speed_out["unc_html_chat"] = {"tps": tps, "tok": nt}
        status(f"unc HTML chat decode: {tps} tok/s ({nt} tok)")
    except Exception:
        speed_out["error"] = traceback.format_exc()

    (ROOT / "speed_results.json").write_text(json.dumps(speed_out, ensure_ascii=False, indent=2), encoding="utf-8")

    summaries = {}
    for _, label in evals:
        sp = ROOT / "model_eval" / label / "summary.json"
        if sp.exists():
            summaries[label] = json.loads(sp.read_text(encoding="utf-8"))

    result = {
        "finished_at": time.strftime("%Y-%m-%d %H:%M:%S"),
        "lora": str(lora_out),
        "sft_q4": sft_q4,
        "unc_q4": str(unc_q4),
        "summaries": summaries,
        "speed": speed_out,
    }
    DONE.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
    status(f"ALL DONE -> {DONE}")


if __name__ == "__main__":
    try:
        main()
    except Exception:
        tb = traceback.format_exc()
        FATAL.write_text(tb, encoding="utf-8")
        status(f"FATAL: {tb[-1500:]}")
        sys.exit(1)
