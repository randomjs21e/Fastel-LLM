"""D2 benchmark harness: Ollama (HTTP streaming) + Fastel CLI, sequential, checkpointed CSV."""
import argparse, json, os, re, subprocess, sys, time, urllib.request, urllib.error

RESULTS = r"D:\exp\desktop\results"
CSV = os.path.join(RESULTS, "d2_matrix.csv")
RAW_OLLAMA = os.path.join(RESULTS, "d2_raw_ollama.txt")
RAW_FASTEL = os.path.join(RESULTS, "d2_raw_fastel.txt")
CSV_COLS = ["engine","model","env","run","tokens_generated","ttft_ms","decode_tps",
            "prompt_tps","load_ms","total_ms","vram_bytes","done_reason"]

MODELS = {
    "qwen25-1.5b-instruct": "fastel-test/qwen25-1.5b-instruct",
    "qwen25-1.5b-abl":      "fastel-test/qwen25-1.5b-abl",
    "qwen3-4b-2507":        "fastel-test/qwen3-4b-2507",
    "qwen3-4b-2507-abl":    "fastel-test/qwen3-4b-2507-abl",
    "gemma3-4b":            "fastel-test/gemma3-4b",
    "gemma3-4b-abl":        "fastel-test/gemma3-4b-abl",
    "edge0-8b":             "fastel-test/edge0-8b",
    "fastellm-2.3-lite":    "fastel-test/fastellm-2.3-lite",
}
GGUF_DIR = r"C:\Users\USER\AppData\Roaming\Fastel\models"
GGUF = {
    "qwen25-1.5b-instruct": os.path.join(GGUF_DIR, "qwen2.5-1.5b-instruct-q4_k_m.gguf"),
    "qwen25-1.5b-abl":      os.path.join(GGUF_DIR, "Qwen2.5-1.5B-Instruct-abliterated.Q4_K_M.gguf"),
    "qwen3-4b-2507":        os.path.join(GGUF_DIR, "Qwen3-4B-Instruct-2507-Q4_K_M.gguf"),
    "qwen3-4b-2507-abl":    os.path.join(GGUF_DIR, "Huihui-Qwen3-4B-Instruct-2507-abliterated.Q4_K_M.gguf"),
    "gemma3-4b":            os.path.join(GGUF_DIR, "gemma-3-4b-it-Q4_K_M.gguf"),
    "gemma3-4b-abl":        os.path.join(GGUF_DIR, "gemma-3-4b-it-abliterated.Q4_K_M.gguf"),
    "edge0-8b":             os.path.join(GGUF_DIR, "edge0-recover-q4_k_m.gguf"),
    "fastellm-2.3-lite":    r"D:\LocalAI\training\release\fastellm-2.3-lite\fastellm-2.3-lite-Q4_K_M.gguf",
}
PROMPT = "Write a short paragraph about Baku in Azerbaijani."
OPTIONS_GPU = dict(num_ctx=4096, num_predict=48, temperature=0.2, top_k=20, top_p=0.9,
                   min_p=0.05, repeat_penalty=1.05, seed=42, num_gpu=99)
OPTIONS_CPU = dict(OPTIONS_GPU, num_gpu=0)


def log_raw(path, text):
    with open(path, "a", encoding="utf-8") as f:
        f.write(text)
        if not text.endswith("\n"):
            f.write("\n")


def csv_row(row):
    exists = os.path.exists(CSV) and os.path.getsize(CSV) > 0
    with open(CSV, "a", newline="", encoding="utf-8") as f:
        import csv as _csv
        w = _csv.DictWriter(f, fieldnames=CSV_COLS)
        if not exists:
            w.writeheader()
        w.writerow(row)
    print("CSV:", ",".join(str(row[c]) for c in CSV_COLS), flush=True)


def http_json(url, payload=None, timeout=300):
    data = json.dumps(payload).encode() if payload is not None else None
    req = urllib.request.Request(url, data=data, method="POST" if data else "GET",
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode())


def ollama_run(host, model, env, run_idx, device):
    opts = dict(OPTIONS_GPU if device == "gpu" else OPTIONS_CPU)
    payload = {"model": model, "prompt": PROMPT, "stream": True, "keep_alive": -1, "options": opts}
    t0 = time.perf_counter()
    ttft_ms = None
    raw_lines = []
    req = urllib.request.Request(f"http://{host}/api/generate", data=json.dumps(payload).encode(),
                                 headers={"Content-Type": "application/json"})
    final = None
    with urllib.request.urlopen(req, timeout=300) as r:
        for line in r:
            line = line.decode("utf-8", "replace").strip()
            if not line:
                continue
            raw_lines.append(line)
            try:
                msg = json.loads(line)
            except Exception:
                continue
            if msg.get("response") and ttft_ms is None:
                ttft_ms = (time.perf_counter() - t0) * 1000.0
            if msg.get("done"):
                final = msg
    wall_ms = (time.perf_counter() - t0) * 1000.0
    if final is None:
        raise RuntimeError(f"no done message for {model} {env} run{run_idx}")
    ps = http_json(f"http://{host}/api/ps")
    vram = 0
    want = model.removesuffix(":latest")
    for m in ps.get("models", []):
        nm = (m.get("name") or m.get("model") or "").removesuffix(":latest")
        if nm == want or nm == want + ":latest" or nm.startswith(want + ":"):
            vram = int(m.get("size_vram", 0))
    try:
        http_json(f"http://{host}/api/generate", {"model": model, "keep_alive": 0})
    except Exception as e:
        log_raw(RAW_OLLAMA, f"[WARN] unload {model} failed: {e}")
    eval_count = final.get("eval_count", 0)
    eval_dur = final.get("eval_duration", 0)
    pe_count = final.get("prompt_eval_count", 0)
    pe_dur = final.get("prompt_eval_duration", 0)
    row = dict(
        engine="ollama", model=model, env=env, run=run_idx,
        tokens_generated=eval_count,
        ttft_ms=round(ttft_ms, 1) if ttft_ms is not None else "",
        decode_tps=round(eval_count / (eval_dur / 1e9), 2) if eval_dur else "",
        prompt_tps=round(pe_count / (pe_dur / 1e9), 2) if pe_dur else "",
        load_ms=round(final.get("load_duration", 0) / 1e6, 1),
        total_ms=round(final.get("total_duration", 0) / 1e6, 1),
        vram_bytes=vram,
        done_reason=final.get("done_reason", ""),
    )
    log_raw(RAW_OLLAMA,
            f"=== ollama {env} {model} run{run_idx} wall_ms={wall_ms:.1f} vram={vram} "
            f"device={device} ===\n" + "\n".join(raw_lines) + "\n")
    if device == "gpu" and vram <= 0:
        raise RuntimeError(f"GPU run but size_vram==0 for {model} ({env} run{run_idx})")
    if device == "cpu" and vram != 0:
        raise RuntimeError(f"CPU run but size_vram={vram} for {model} ({env} run{run_idx})")
    csv_row(row)
    return row


def fastel_run(exe, cwd, model, env, run_idx, cpu):
    gguf = GGUF[model]
    cmd = [exe, "bench", gguf, "--ctx", "4096", "--tokens", "48"]
    if cpu:
        cmd.append("--cpu")
    t0 = time.perf_counter()
    p = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=300,
                       encoding="utf-8", errors="replace")
    wall_ms = (time.perf_counter() - t0) * 1000.0
    out = (p.stdout or "") + (p.stderr or "")
    log_raw(RAW_FASTEL, f"=== fastel {env} {model} run{run_idx} exit={p.returncode} "
                        f"wall_ms={wall_ms:.1f} ===\n{out}\n")
    if p.returncode != 0:
        raise RuntimeError(f"fastel exit {p.returncode} for {model} {env} run{run_idx}")
    def grab(pat, default=""):
        m = re.search(pat, out)
        return m.group(1) if m else default
    row = dict(
        engine="fastel", model=model, env=env, run=run_idx,
        tokens_generated=grab(r"generated\s+(\d+)\s+tokens", "0"),
        ttft_ms=grab(r"time to 1st token\s+([\d.]+)\s*ms"),
        decode_tps=grab(r"decode\s+([\d.]+)\s*tok/s"),
        prompt_tps="", load_ms="", total_ms=round(wall_ms, 1),
        vram_bytes="", done_reason="ok",
    )
    csv_row(row)
    return row


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)

    o = sub.add_parser("ollama")
    o.add_argument("--host", required=True)
    o.add_argument("--env", required=True)
    o.add_argument("--models", required=True)
    o.add_argument("--device", choices=["gpu", "cpu"], required=True)
    o.add_argument("--runs", type=int, default=2)

    f = sub.add_parser("fastel")
    f.add_argument("--exe", required=True)
    f.add_argument("--env", required=True)
    f.add_argument("--models", required=True)
    f.add_argument("--cpu", action="store_true")
    f.add_argument("--runs", type=int, default=2)

    args = ap.parse_args()
    names = [m.strip() for m in args.models.split(",") if m.strip()]
    for n in names:
        if n not in MODELS:
            sys.exit(f"unknown model {n}")

    if args.cmd == "ollama":
        tags = http_json(f"http://{args.host}/api/tags")
        have = {m["name"].removesuffix(":latest") for m in tags.get("models", [])}
        missing = [MODELS[n] for n in names
                   if MODELS[n].removesuffix(":latest") not in have]
        if missing:
            sys.exit(f"server {args.host} missing models: {missing}")
        for n in names:
            for r in range(1, args.runs + 1):
                row = ollama_run(args.host, MODELS[n], args.env, r, args.device)
                print(f"done {n} run{r}: ttft={row['ttft_ms']} tps={row['decode_tps']}", flush=True)
    else:
        cwd = os.path.dirname(args.exe)
        for n in names:
            for r in range(1, args.runs + 1):
                row = fastel_run(args.exe, cwd, n, args.env, r, args.cpu)
                print(f"done {n} run{r}: ttft={row['ttft_ms']} tps={row['decode_tps']}", flush=True)


if __name__ == "__main__":
    main()
