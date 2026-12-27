"""Interleaved A/B benchmark: pre-change (Dec 16) vs new Fastel binaries.

Alternating old/new runs in the same thermal/power environment removes laptop
clock-ramp and dynamic power drift bias. Appends JSONL rows incrementally.
"""
import json, re, statistics, subprocess, sys, time

OUT = r"D:\LocalAI\benchmarks\speed_ab_results.jsonl"
M_DIR = r"C:\Users\USER\AppData\Roaming\Fastel\models"
MODELS = {
    "qwen25-1.5b": M_DIR + r"\qwen2.5-1.5b-instruct-q4_k_m.gguf",
    "qwen3-4b": M_DIR + r"\Qwen3-4B-Instruct-2507-Q4_K_M.gguf",
    "gemma3-4b": M_DIR + r"\gemma-3-4b-it-Q4_K_M.gguf",
    "edge0-8b": M_DIR + r"\edge0-recover-q4_k_m.gguf",
    "qwen3-30b-a3b": r"D:\models\Huihui-Qwen3-30B-A3B-Q4_K_M.gguf",
}

BIN = {
    "old-vk": (r"D:\LocalAI\build\baseline-old\vk\fastel_cli.exe", False),
    "new-vk": (r"D:\LocalAI\build\engine-win-vk\bin\Release\fastel_cli.exe", True),
    "old-cpu": (r"D:\LocalAI\build\baseline-old\cpu\fastel_cli.exe", False),
    "new-cpu": (r"D:\LocalAI\build\engine-win-cuda\bin\fastel_cli.exe", True),
}

def one_run(eng, model, tokens=128):
    exe, is_new = BIN[eng]
    cmd = [exe, "bench", model, "--ctx", "4096", "--tokens", str(tokens)]
    if eng == "new-cpu":
        cmd.append("--cpu")
    t0 = time.time()
    p = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=600)
    wall = (time.time() - t0) * 1000
    out = p.stdout
    def g(pat):
        m = re.search(pat, out)
        return float(m.group(1)) if m else None
    cap_m = re.search(r"working-set cap\s+([\d.]+)\s+GB", out)
    return {
        "decode_tps": g(r"decode\s+([\d.]+)\s+tok/s"),
        "prefill_tps": g(r"prefill\s+([\d.]+)\s+tok/s"),
        "ttft_ms": g(r"time to 1st token\s+(\d+)\s+ms"),
        "rss_mb": (lambda m: round(float(m.group(1)) * (1024 if m.group(2) == "GB" else 1), 1) if m else None)(re.search(r"peak rss\s+([\d.]+)\s+(GB|MB)", out)),
        "ws_cap_gb": float(cap_m.group(1)) if cap_m else 0.0,
        "wall_ms": round(wall, 0),
        "rc": p.returncode,
    }

def run_block(name, eng_list, mkeys, tokens, pairs=3):
    done = set()
    try:
        with open(OUT, encoding="utf-8") as f:
            for line in f:
                d = json.loads(line)
                done.add((d["block"], d["eng"], d["model"], d["round"]))
    except FileNotFoundError:
        pass
    for mk in mkeys:
        mp = MODELS[mk]
        # warmup once per model/backend group with new engine
        warm_eng = "new-cpu" if "cpu" in name else "new-vk"
        subprocess.run([BIN[warm_eng][0], "bench", mp, "--ctx", "4096", "--tokens", "32"],
                       capture_output=True, timeout=600)
        for r in range(pairs):
            for eng in eng_list:
                if (name, eng, mk, r) in done:
                    continue
                res = one_run(eng, mp, tokens)
                row = {"block": name, "eng": eng, "model": mk, "round": r, **res}
                with open(OUT, "a", encoding="utf-8") as f:
                    f.write(json.dumps(row) + "\n")
                print(f"{name:10s} {eng:8s} {mk:14s} r={r} dec={res['decode_tps']} ttft={res['ttft_ms']} cap={res['ws_cap_gb']}GB rss={res['rss_mb']}MB rc={res['rc']}", flush=True)

if __name__ == "__main__":
    part = sys.argv[1] if len(sys.argv) > 1 else "all"
    if part in ("all", "vk"):
        run_block("vk", ["old-vk", "new-vk"], ["qwen25-1.5b", "qwen3-4b", "gemma3-4b", "edge0-8b"], 128, 3)
        run_block("vk-30b", ["old-vk", "new-vk"], ["qwen3-30b-a3b"], 96, 3)
    if part in ("all", "cpu"):
        run_block("cpu", ["old-cpu", "new-cpu"], ["qwen25-1.5b", "qwen3-4b", "gemma3-4b"], 96, 3)
    if part in ("all", "cuda"):
        # new CUDA measured after interleaved VK runs as reference column
        BIN["old-vk"] = (BIN["old-vk"][0], False)
        pass
