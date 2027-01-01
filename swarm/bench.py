#!/usr/bin/env python
"""Fastel swarm benchmark harness (C02).

Usage:
  python D:\\Fastel\\swarm\\bench.py --url http://127.0.0.1:11451 --model <id> [--engine-a|--engine-b|--label NAME]
         [--prompt "..."] [--prompts-file file.txt] [--max-tokens 128] [--runs 3] [--temp 0.5] [--out report.json]
         [--no-lock] [--force]

Rules enforced: AC power, no active download_new_models.py, bench lock (unless --no-lock / --force).
Measures per run: ttft_s, total_s, decode_tok_s (from usage.completion_tokens & first/last stream chunk),
server-reported timings if present. Writes JSON and prints median summary.
"""
import argparse, json, os, statistics, sys, time, urllib.request
from pathlib import Path

LOCK = Path(r"D:\Fastel\swarm\locks\bench.lock")

try:
    import psutil
except Exception:
    psutil = None


def check_env():
    msgs = []
    if psutil:
        bat = psutil.sensors_battery()
        if bat is not None and not bat.power_plugged:
            msgs.append("BATTERY (AC required!)")
        for p in psutil.process_iter(["name", "cmdline"]):
            cmd = " ".join(p.info.get("cmdline") or []).lower()
            if "download_new_models.py" in cmd:
                msgs.append("download_new_models.py is running")
                break
    return msgs


def acquire_lock(force=False, no_lock=False):
    if no_lock:
        return True
    if force and LOCK.exists():
        LOCK.unlink()
    try:
        fd = os.open(str(LOCK), os.O_CREAT | os.O_EXCL | os.O_WRONLY)
        os.write(fd, json.dumps({"pid": os.getpid(), "time": time.time()}).encode())
        os.close(fd)
        return True
    except FileExistsError:
        return False


def release_lock():
    try:
        LOCK.unlink()
    except OSError:
        pass


def run_once(url, model, prompt, max_tokens, temp, timeout=900, stream=True):
    body = {
        "model": model,
        "messages": [{"role": "user", "content": prompt}],
        "temperature": temp,
        "max_tokens": max_tokens,
        "stream": stream,
        "stream_options": {"include_usage": True},
    }
    req = urllib.request.Request(
        url.rstrip("/") + "/v1/chat/completions",
        data=json.dumps(body).encode("utf-8"),
        headers={"Content-Type": "application/json", "Authorization": "Bearer fastel"},
    )
    t0 = time.time()
    first = None
    last = None
    chunks = 0
    text_parts = []
    usage = None
    timings = None
    with urllib.request.urlopen(req, timeout=timeout) as r:
        ctype = r.headers.get("Content-Type", "")
        if stream and "text/event-stream" in ctype:
            while True:
                raw = r.readline()
                if not raw:
                    break
                line = raw.decode("utf-8", errors="replace").strip()
                if not line.startswith("data:"):
                    continue
                payload = line[5:].strip()
                if payload == "[DONE]":
                    break
                try:
                    j = json.loads(payload)
                except Exception:
                    continue
                if j.get("usage"):
                    usage = j["usage"]
                if j.get("timings"):
                    timings = j["timings"]
                ch = (j.get("choices") or [{}])[0]
                delta = (ch.get("delta") or {}).get("content")
                if delta:
                    now = time.time()
                    if first is None:
                        first = now
                    last = now
                    chunks += 1
                    text_parts.append(delta)
        else:
            data = r.read().decode("utf-8", errors="replace")
            try:
                j = json.loads(data)
                text_parts.append(((j.get("choices") or [{}])[0].get("message") or {}).get("content", ""))
                usage = j.get("usage")
                timings = j.get("timings")
            except Exception:
                text_parts.append(data)
    total = time.time() - t0
    text = "".join(text_parts)
    out_tokens = None
    if usage and isinstance(usage, dict):
        out_tokens = usage.get("completion_tokens")
    if out_tokens is None and timings and isinstance(timings, dict):
        out_tokens = timings.get("predicted_n")
    if out_tokens is None:
        out_tokens = chunks  # chunk count fallback
    ttft = (first - t0) if first is not None else None
    decode_s = (last - first) if (first is not None and last is not None) else None
    decode_tok_s = None
    if decode_s and decode_s > 0 and out_tokens:
        decode_tok_s = max(out_tokens - 1, 1) / decode_s if stream and chunks > 1 else out_tokens / decode_s
    srv = None
    if isinstance(timings, dict):
        srv = {k: timings.get(k) for k in ("predicted_per_second", "predicted_n", "prompt_per_second", "prompt_n") if k in timings}
    return {
        "ttft_s": round(ttft, 3) if ttft is not None else None,
        "total_s": round(total, 2),
        "out_tokens": out_tokens,
        "decode_tok_s_stream": round(decode_tok_s, 2) if decode_tok_s else None,
        "server_timings": srv,
        "text": text.strip()[:400],
    }


def median_or_none(xs):
    xs = [x for x in xs if x is not None]
    return round(statistics.median(xs), 2) if xs else None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", required=True)
    ap.add_argument("--model", default=None)
    ap.add_argument("--prompt", default=None)
    ap.add_argument("--prompts-file", default=None)
    ap.add_argument("--max-tokens", type=int, default=128)
    ap.add_argument("--runs", type=int, default=3)
    ap.add_argument("--temp", type=float, default=0.5)
    ap.add_argument("--label", default="")
    ap.add_argument("--out", default=None)
    ap.add_argument("--no-lock", action="store_true")
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--non-stream", action="store_true")
    a = ap.parse_args()

    problems = check_env()
    if problems and not a.force:
        print("ENV BLOCK:", "; ".join(problems), "-> use --force only if you know what you are doing", flush=True)
        if any("BATTERY" in p for p in problems):
            sys.exit(2)
        if any("download" in p for p in problems):
            sys.exit(3)
    locked = acquire_lock(force=a.force, no_lock=a.no_lock)
    if not locked:
        print("BENCH LOCK BUSY:", LOCK, flush=True)
        sys.exit(4)
    try:
        prompts = []
        if a.prompt:
            prompts.append(a.prompt)
        if a.prompts_file:
            prompts += [l.strip() for l in open(a.prompts_file, encoding="utf-8") if l.strip()]
        if not prompts:
            prompts = ["Azərbaycanın paytaxtı haradır? 3 cümlə ilə izah et."]
        model = a.model
        if not model:
            try:
                with urllib.request.urlopen(a.url.rstrip("/") + "/v1/models", timeout=15) as r:
                    model = json.loads(r.read().decode())["data"][0]["id"]
            except Exception as e:
                print("cannot discover model:", e); sys.exit(5)
        result = {"label": a.label, "url": a.url, "model": model, "runs": a.runs, "max_tokens": a.max_tokens,
                  "temp": a.temp, "time": time.strftime("%Y-%m-%d %H:%M:%S"), "prompts": []}
        for prompt in prompts:
            runs = []
            for i in range(a.runs):
                try:
                    r = run_once(a.url, model, prompt, a.max_tokens, a.temp, stream=not a.non_stream)
                except Exception as e:
                    r = {"error": repr(e)[:200]}
                runs.append(r)
                print(f"[{a.label or model}] run {i+1}/{a.runs}: ttft={r.get('ttft_s')} tok={r.get('out_tokens')} "
                      f"tps={r.get('decode_tok_s_stream')} srv={r.get('server_timings')} total={r.get('total_s')}s"
                      + (f" ERR={r.get('error')}" if r.get("error") else ""), flush=True)
            srv_tps = [((r.get("server_timings") or {}).get("predicted_per_second")) for r in runs]
            summary = {
                "prompt": prompt[:120],
                "ttft_s_median": median_or_none([r.get("ttft_s") for r in runs]),
                "decode_tok_s_median": median_or_none([r.get("decode_tok_s_stream") for r in runs]),
                "server_tps_median": median_or_none(srv_tps),
                "out_tokens_median": median_or_none([r.get("out_tokens") for r in runs]),
                "total_s_median": median_or_none([r.get("total_s") for r in runs]),
                "sample_text": (runs[0].get("text") or "")[:300] if runs else "",
            }
            result["prompts"].append({"prompt": prompt, "runs": runs, "summary": summary})
            print("  SUMMARY:", json.dumps(summary, ensure_ascii=False), flush=True)
        out = Path(a.out) if a.out else Path(r"D:\Fastel\swarm\reports") / f"bench_{a.label or 'run'}.json".replace(" ", "_")
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(json.dumps(result, ensure_ascii=False, indent=1), encoding="utf-8")
        print("saved", out, flush=True)
    finally:
        if not a.no_lock:
            release_lock()


if __name__ == "__main__":
    main()
