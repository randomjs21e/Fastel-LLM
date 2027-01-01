"""Interleaved Fastel vs Ollama benchmark on the exact same GGUF weights.

Runs an isolated Ollama server on 127.0.0.1:11439 with OLLAMA_MODELS on D: so the
user's existing Ollama library (port 11434, C: drive) is never touched.
Each Ollama measured run unloads the model first (cold load like fastel_cli),
and load_duration is reported separately from net TTFT.
"""
import json, os, subprocess, time, urllib.request

PORT = 11439
HOST = f"127.0.0.1:{PORT}"
MODELS_DIR = r"D:\ollama-bench\models"
OUT_JSONL = r"D:\Fastel\benchmarks\ollama_vs_fastel.jsonl"
OLLAMA_EXE = r"C:\Users\USER\AppData\Local\Programs\Ollama\ollama.exe"

M_DIR = r"C:\Users\USER\AppData\Roaming\Fastel\models"
MODELS = {
    "qwen25-1.5b": M_DIR + r"\qwen2.5-1.5b-instruct-q4_k_m.gguf",
    "qwen3-4b": M_DIR + r"\Qwen3-4B-Instruct-2507-Q4_K_M.gguf",
    "gemma3-4b": M_DIR + r"\gemma-3-4b-it-Q4_K_M.gguf",
    "edge0-8b": M_DIR + r"\edge0-recover-q4_k_m.gguf",
    "qwen3-30b-a3b": r"D:\models\Huihui-Qwen3-30B-A3B-Q4_K_M.gguf",
}

FASTEL = {
    "fastel-cuda": (r"D:\Fastel\build\engine-win-cuda\bin\fastel_cli.exe", []),
    "fastel-vk": (r"D:\Fastel\build\engine-win-vk\bin\Release\fastel_cli.exe", []),
    "fastel-cpu": (r"D:\Fastel\build\engine-win-cuda\bin\fastel_cli.exe", ["--cpu"]),
}

PROMPT = "Write a short paragraph about Baku in Azerbaijani."
BASE_OPTS = dict(num_ctx=4096, temperature=0.2, top_k=20, top_p=0.9,
                 min_p=0.05, repeat_penalty=1.05, seed=42)


def http_post(path, payload, timeout=900):
    data = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(f"http://{HOST}{path}", data=data, method="POST",
                                 headers={"Content-Type": "application/json"})
    return urllib.request.urlopen(req, timeout=timeout)


def start_server(extra_env=None):
    env = dict(os.environ)
    env.pop("OLLAMA_FLASH_ATTENTION", None)
    env.pop("OLLAMA_KV_CACHE_TYPE", None)
    env["OLLAMA_HOST"] = HOST
    env["OLLAMA_MODELS"] = MODELS_DIR
    env["OLLAMA_NUM_PARALLEL"] = "1"
    env["OLLAMA_MAX_LOADED_MODELS"] = "1"
    if extra_env:
        env.update(extra_env)
    proc = subprocess.Popen([OLLAMA_EXE, "serve"], env=env,
                            stdout=open(r"D:\Fastel\benchmarks\ollama_bench_server.log", "ab"),
                            stderr=subprocess.STDOUT)
    deadline = time.time() + 60
    while time.time() < deadline:
        try:
            with urllib.request.urlopen(f"http://{HOST}/api/tags", timeout=2):
                return proc
        except Exception:
            time.sleep(1)
    proc.terminate()
    raise RuntimeError("Ollama bench server did not become ready")


def stop_server(proc):
    try:
        proc.terminate()
        proc.wait(timeout=20)
    except Exception:
        proc.kill()


def ensure_models(keys):
    env = dict(os.environ, OLLAMA_HOST=HOST, OLLAMA_MODELS=MODELS_DIR)
    for k in keys:
        name = f"abench/{k}"
        r = subprocess.run([OLLAMA_EXE, "list"], env=env, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=30)
        if name + ":latest" in r.stdout or name in r.stdout.split():
            continue
        modelfile = os.path.join(MODELS_DIR, f"Modelfile.{k}")
        os.makedirs(MODELS_DIR, exist_ok=True)
        with open(modelfile, "w", encoding="utf-8") as f:
            f.write(f'FROM "{MODELS[k]}"\n')
        print(f"ollama create {name} ...", flush=True)
        cr = subprocess.run([OLLAMA_EXE, "create", name, "-f", modelfile], env=env,
                            capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=900)
        if cr.returncode != 0:
            print(f"  create failed for {name}: {(cr.stderr or cr.stdout)[-300:]}", flush=True)


def ollama_gen(model_name, n_predict, num_gpu=None):
    opts = dict(BASE_OPTS, num_predict=n_predict)
    if num_gpu is not None:
        opts["num_gpu"] = num_gpu
    payload = {"model": model_name, "prompt": PROMPT, "stream": True, "keep_alive": -1, "options": opts}
    t0 = time.perf_counter()
    ttft_ms = None
    final = None
    with http_post("/api/generate", payload) as r:
        for line in r:
            msg = json.loads(line.decode("utf-8", "replace"))
            if msg.get("response") and ttft_ms is None:
                ttft_ms = (time.perf_counter() - t0) * 1000.0
            if msg.get("done"):
                final = msg
    # unload so next run is cold
    try:
        with http_post("/api/generate", {"model": model_name, "keep_alive": 0}, timeout=60):
            pass
    except Exception:
        pass
    load_ms = final.get("load_duration", 0) / 1e6
    eval_n = final.get("eval_count", 0)
    eval_s = final.get("eval_duration", 1) / 1e9
    pe_n = final.get("prompt_eval_count", 0)
    pe_s = final.get("prompt_eval_duration", 1) / 1e9
    return {
        "decode_tps": round(eval_n / eval_s, 2) if eval_s else None,
        "prefill_tps": round(pe_n / pe_s, 2) if pe_s else None,
        "ttft_ms": round(ttft_ms - load_ms, 1) if ttft_ms else None,
        "load_ms": round(load_ms, 0),
        "n_gen": eval_n,
    }


def fastel_gen(eng, path, n_predict):
    exe, extra = FASTEL[eng]
    cmd = [exe, "bench", path, "--ctx", "4096", "--tokens", str(n_predict)] + extra
    p = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=600)
    import re
    def g(pat):
        m = re.search(pat, p.stdout)
        return float(m.group(1)) if m else None
    return {
        "decode_tps": g(r"decode\s+([\d.]+)\s+tok/s"),
        "prefill_tps": g(r"prefill\s+([\d.]+)\s+tok/s"),
        "ttft_ms": g(r"time to 1st token\s+(\d+)\s+ms"),
        "rc": p.returncode,
    }


def main():
    import sys
    mode = sys.argv[1] if len(sys.argv) > 1 else "default"
    keys = ["qwen25-1.5b", "qwen3-4b", "gemma3-4b", "edge0-8b", "qwen3-30b-a3b"]
    if mode == "gpu-small":
        keys = ["qwen25-1.5b", "qwen3-4b", "gemma3-4b", "edge0-8b"]

    extra_env = {}
    if mode == "tuned":
        extra_env = {"OLLAMA_FLASH_ATTENTION": "1", "OLLAMA_KV_CACHE_TYPE": "q8_0"}

    proc = start_server(extra_env)
    try:
        ensure_models(keys)
        pairs = [
            ("gpu", ["fastel-cuda", "ollama-gpu"], ["qwen25-1.5b", "qwen3-4b", "gemma3-4b", "edge0-8b", "qwen3-30b-a3b"]),
            ("cpu", ["fastel-cpu", "ollama-cpu"], ["qwen25-1.5b", "qwen3-4b"]),
        ] if mode == "default" else [
            ("gpu", ["fastel-cuda", "ollama-gpu"], keys),
        ]
        if mode == "part2":
            ensure_models(["qwen3-30b-a3b"])
            m = "qwen3-30b-a3b"
            # Warm up Ollama auto-offload once (model already created)
            ollama_gen(f"abench/{m}", 32, None)
            for eng, fn in [
                ("fastel-cuda", lambda: fastel_gen("fastel-cuda", MODELS[m], 128)),
                ("fastel-vk", lambda: fastel_gen("fastel-vk", MODELS[m], 128)),
                ("ollama-gpu", lambda: ollama_gen(f"abench/{m}", 128, None)),
            ]:
                if eng != "ollama-gpu":
                    fn()  # warm
                for r in range(3):
                    try:
                        res = fn()
                    except Exception as e:
                        res = {"decode_tps": None, "error": str(e)}
                    row = {"block": "part2-30b", "eng": eng, "model": m, "round": r, **res}
                    with open(OUT_JSONL, "a", encoding="utf-8") as f:
                        f.write(json.dumps(row) + "\n")
                    print(f"part2-30b {eng:13s} {m} r={r} dec={res.get('decode_tps')} ttft={res.get('ttft_ms')} err={res.get('error')}", flush=True)
            # CPU comparison on dense models that fit in 16.8 GB RAM
            for mk in ["qwen25-1.5b", "qwen3-4b"]:
                ensure_models([mk])
                ollama_gen(f"abench/{mk}", 32, 0)
                fastel_gen("fastel-cpu", MODELS[mk], 32)
                for r in range(3):
                    for eng in ["fastel-cpu", "ollama-cpu"]:
                        try:
                            res = (fastel_gen(eng, MODELS[mk], 96) if eng == "fastel-cpu"
                                   else ollama_gen(f"abench/{mk}", 96, 0))
                        except Exception as e:
                            res = {"decode_tps": None, "error": str(e)}
                        row = {"block": "part2-cpu", "eng": eng, "model": mk, "round": r, **res}
                        with open(OUT_JSONL, "a", encoding="utf-8") as f:
                            f.write(json.dumps(row) + "\n")
                        print(f"part2-cpu {eng:13s} {mk} r={r} dec={res.get('decode_tps')} ttft={res.get('ttft_ms')} err={res.get('error')}", flush=True)
            return

        rounds = 3
        for blk, engines, mkeys in pairs:
            for mk in mkeys:
                # warmup
                ollama_gen(f"abench/{mk}", 32, 99 if blk == "gpu" else 0)
                fastel_gen("fastel-cuda" if blk == "gpu" else "fastel-cpu", MODELS[mk], 32)
                for r in range(rounds):
                    for eng in engines:
                        tag = mode + "-" + blk
                        if eng.startswith("ollama"):
                            res = ollama_gen(f"abench/{mk}", 128 if blk == "gpu" else 96, 99 if blk == "gpu" else 0)
                        else:
                            res = fastel_gen(eng, MODELS[mk], 128 if blk == "gpu" else 96)
                        row = {"block": tag, "eng": eng, "model": mk, "round": r, **res}
                        with open(OUT_JSONL, "a", encoding="utf-8") as f:
                            f.write(json.dumps(row) + "\n")
                        print(f"{tag:14s} {eng:13s} {mk:14s} r={r} dec={res['decode_tps']} pre={res['prefill_tps']} ttft={res['ttft_ms']}ms", flush=True)
    finally:
        stop_server(proc)


if __name__ == "__main__":
    main()
