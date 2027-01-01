#!/usr/bin/env python
"""Fastel Server launcher (OpenAI-compatible local server on 127.0.0.1:11435).

Usage:
  python D:\\Fastel\\fastel_server\\fastel_server.py list
  python D:\\Fastel\\fastel_server\\fastel_server.py run [model-key] [--port 11435] [--extra "..."]
  python D:\\Fastel\\fastel_server\\fastel_server.py stop
  python D:\\Fastel\\fastel_server\\fastel_server.py status

Reads profiles.json (same folder). Default model = profiles.default_model.
"""
import argparse, json, os, signal, subprocess, sys, time, urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROFILES = HERE / "profiles.json"
PIDFILE = HERE / "fastel_server.pid"
LOGFILE = HERE / "fastel_server.log"
LOCK = Path(r"D:\Fastel\swarm\locks\bench.lock")


def load():
    return json.loads(PROFILES.read_text(encoding="utf-8"))


def pid_alive(pid):
    try:
        import psutil
        return psutil.pid_exists(pid)
    except Exception:
        try:
            os.kill(pid, 0)
            return True
        except OSError:
            return False


def stop():
    if PIDFILE.exists():
        try:
            pid = int(PIDFILE.read_text().strip())
            if pid_alive(pid):
                import psutil
                p = psutil.Process(pid)
                for c in p.children(recursive=True):
                    try:
                        c.kill()
                    except Exception:
                        pass
                p.kill()
                print("stopped pid", pid)
            else:
                print("no running process for pid", pid)
        except Exception as e:
            print("stop error:", e)
        try:
            PIDFILE.unlink()
        except OSError:
            pass
    else:
        print("not running (no pid file)")


def status(cfg):
    running = False
    if PIDFILE.exists():
        try:
            running = pid_alive(int(PIDFILE.read_text().strip()))
        except Exception:
            pass
    port = cfg.get("port", 11435)
    url = f"http://{cfg.get('host', '127.0.0.1')}:{port}"
    body = None
    try:
        with urllib.request.urlopen(url + "/health", timeout=3) as r:
            body = r.read().decode("utf-8", errors="replace")
    except Exception as e:
        body = f"(health unreachable: {e})"
    print("running:", running, "| pid:", PIDFILE.read_text().strip() if PIDFILE.exists() else "-")
    print("base_url:", url + "/v1")
    print("health:", body)


def run(args):
    cfg = load()
    key = args.model or cfg.get("default_model")
    prof = cfg["profiles"].get(key)
    if not prof:
        print("unknown model key:", key, "| available:", ", ".join(cfg["profiles"]))
        sys.exit(2)
    exe = Path(cfg["server_exe"])
    if not exe.exists():
        print("server exe missing:", exe)
        sys.exit(2)
    stop()  # only stops a server started by this launcher (pid file)
    models_dir = Path(cfg.get("models_dir", r"D:\Fastel\models"))
    model_path = models_dir / prof["file"]
    if not model_path.exists():
        print("model file missing:", model_path)
        sys.exit(2)
    port = args.port or cfg.get("port", 11435)
    host = cfg.get("host", "127.0.0.1")
    cmd = [str(exe), "--host", host, "--port", str(port), "-m", str(model_path), "--alias", key, "--jinja"]
    if prof.get("draft"):
        cmd += ["-md", str(models_dir / prof["draft"])]
    cmd += list(prof.get("args", []))
    if args.extra:
        cmd += args.extra.split() if isinstance(args.extra, str) else list(args.extra)
    env = os.environ.copy()
    env["PATH"] = str(exe.parent) + os.pathsep + env.get("PATH", "")
    env.update({k: str(v) for k, v in (prof.get("env") or {}).items()})
    log = open(LOGFILE, "ab")
    log.write((f"\n=== {time.strftime('%Y-%m-%d %H:%M:%S')} start {key} port {port}\n" + " ".join(cmd) + "\n").encode("utf-8"))
    log.flush()
    creation = 0
    if os.name == "nt":
        creation = subprocess.CREATE_NEW_PROCESS_GROUP | subprocess.DETACHED_PROCESS
    p = subprocess.Popen(cmd, cwd=str(exe.parent), env=env, stdout=log, stderr=subprocess.STDOUT, creationflags=creation if os.name == "nt" else 0)
    PIDFILE.write_text(str(p.pid), encoding="utf-8")
    print(f"started {key} pid={p.pid} -> {host}:{port}/v1  (log: {LOGFILE})")
    # wait for health
    url = f"http://{host}:{port}/health"
    ok = False
    t0 = time.time()
    while time.time() - t0 < args.wait:
        time.sleep(0.5)
        if p.poll() is not None:
            print("server exited early, code", p.poll(), "- see log", LOGFILE)
            break
        try:
            with urllib.request.urlopen(url, timeout=2) as r:
                if r.status == 200:
                    ok = True
                    break
        except Exception:
            pass
    print("ready" if ok else "not ready yet (still loading? check log)")
    if ok:
        try:
            with urllib.request.urlopen(f"http://{host}:{port}/v1/models", timeout=3) as r:
                print("models:", r.read().decode("utf-8", errors="replace")[:300])
        except Exception as e:
            print("models err:", e)


def main():
    cfg = load()
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd")
    sub.add_parser("list")
    r = sub.add_parser("run")
    r.add_argument("model", nargs="?")
    r.add_argument("--port", type=int)
    r.add_argument("--extra", default="")
    r.add_argument("--wait", type=int, default=90)
    sub.add_parser("stop")
    sub.add_parser("status")
    a = ap.parse_args()
    if a.cmd == "list" or not a.cmd:
        print("Fastel Server profiles:", cfg.get("engine"))
        for k, p in cfg["profiles"].items():
            m = p.get("measured", {})
            print(f"  {k:<16} {p['title']:<40} tok/s ~{m.get('decode_tok_s_median', '?')}  [{p['file']}]")
    elif a.cmd == "run":
        run(a)
    elif a.cmd == "stop":
        stop()
    elif a.cmd == "status":
        status(cfg)


if __name__ == "__main__":
    main()
