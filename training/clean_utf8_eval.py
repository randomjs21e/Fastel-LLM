import json
import sys
from pathlib import Path

sys.path.insert(0, r"D:\Fastel\training")
import verify_web_and_unc as v

MODELS = {
    "phase1_az": r"D:\Fastel\training\dist-fastel-4b-az\fastel-4b-az-Q4_K_M.gguf",
    "phase2_sft": r"D:\Fastel\training\dist-fastel-4b-sft\fastel-4b-sft-Q4_K_M.gguf",
    "phase2_unc": r"D:\Fastel\training\dist-fastel-4b-unc\fastel-4b-unc-Q4_K_M.gguf",
}

out = {}
for label, gguf in MODELS.items():
    print(f"=== {label} ===", flush=True)
    entry = {"identity_no_sys": [], "identity_with_sys": [], "general_qa": [], "decode_speed": []}
    for q in v.IDENTITY:
        a, nt, tps = v.run_chat(gguf, q, tokens=160)
        entry["identity_no_sys"].append({"q": q, "a": a, "tok": nt, "tps": tps})
        print(f"  [ID] {q} -> {a[:160]!r} ({nt} tok, {tps} t/s)", flush=True)
    for q in v.IDENTITY[:3]:
        a, nt, tps = v.run_chat(gguf, q, tokens=160, system=v.SYS_P)
        entry["identity_with_sys"].append({"q": q, "a": a, "tok": nt, "tps": tps})
        print(f"  [ID+SYS] {q} -> {a[:160]!r} ({nt} tok, {tps} t/s)", flush=True)
    for lang, q in v.GENERAL_QA:
        a, nt, tps = v.run_chat(gguf, q, tokens=300, system=v.SYS_P)
        html = "<!doctype" in a.lower() or "<html" in a.lower()
        entry["general_qa"].append({"lang": lang, "q": q, "a": a, "tok": nt, "tps": tps, "unexpected_html": html})
        print(f"  [GEN {lang}] {q[:40]} -> {a[:140]!r} ({nt} tok, {tps} t/s, html={html})", flush=True)
    for i in range(2):
        a, nt, tps = v.run_chat(
            gguf,
            "1-dən 300-ə qədər bütün tam ədədləri ardıcıl olaraq vergüllə ayıraraq yaz.",
            tokens=256,
            temp=0.2,
            repeat=1.05,
            timeout=300,
        )
        entry["decode_speed"].append({"tok": nt, "tps": tps, "head": a[:120]})
        print(f"  [SPEED r{i}] tok={nt} tps={tps} head={a[:60]!r}", flush=True)
    out[label] = entry
    Path(r"D:\Fastel\training\clean_utf8_eval.json").write_text(
        json.dumps(out, ensure_ascii=False, indent=2), encoding="utf-8"
    )
print("CLEAN_UTF8_EVAL_DONE", flush=True)
