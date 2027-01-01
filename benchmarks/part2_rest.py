import importlib.util
import json

spec = importlib.util.spec_from_file_location("ovf", r"D:\Fastel\benchmarks\ollama_vs_fastel.py")
ovf = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ovf)


def save(row):
    with open(ovf.OUT_JSONL, "a", encoding="utf-8") as f:
        f.write(json.dumps(row) + "\n")
    print(row, flush=True)


proc = ovf.start_server()
try:
    m = "qwen3-30b-a3b"
    ovf.ensure_models([m])
    for r in (1, 2):
        try:
            res = ovf.ollama_gen(f"abench/{m}", 128, None)
        except Exception as e:
            res = {"decode_tps": None, "error": str(e)}
        save({"block": "part2-30b", "eng": "ollama-gpu", "model": m, "round": r, **res})

    for mk in ("qwen25-1.5b", "qwen3-4b"):
        ovf.ensure_models([mk])
        ovf.ollama_gen(f"abench/{mk}", 32, 0)
        ovf.fastel_gen("fastel-cpu", ovf.MODELS[mk], 32)
        for r in (0, 1):
            for eng in ("fastel-cpu", "ollama-cpu"):
                try:
                    res = (ovf.fastel_gen(eng, ovf.MODELS[mk], 96) if eng == "fastel-cpu"
                           else ovf.ollama_gen(f"abench/{mk}", 96, 0))
                except Exception as e:
                    res = {"decode_tps": None, "error": str(e)}
                save({"block": "part2-cpu", "eng": eng, "model": mk, "round": r, **res})
finally:
    ovf.stop_server(proc)
print("PART2 REST DONE", flush=True)
