import json
import sys
from pathlib import Path

sys.stdout.reconfigure(encoding="utf-8")
import verify_web_and_unc as v

MODELS = {
    "phase1_az": r"D:\Fastel\training\dist-fastel-4b-az\fastel-4b-az-Q4_K_M.gguf",
    "phase2_sft": r"D:\Fastel\training\dist-fastel-4b-sft\fastel-4b-sft-Q4_K_M.gguf",
    "phase2_unc": r"D:\Fastel\training\dist-fastel-4b-unc\fastel-4b-unc-Q4_K_M.gguf",
}
Q = "Azərbaycanın iqtisadiyyatı haqqında 5 cümləlik məlumat yaz."

out = {}
for label, gguf in MODELS.items():
    out[label] = {}
    for mode, sys_p in [("no_sys", None), ("with_sys", "Sən Fastel-sən, Azərbaycan dilində köməkçisən.")]:
        text, nt, tps = v.run_chat(gguf, Q, tokens=256, system=sys_p, temp=0.7, repeat=1.05)
        out[label][mode] = {"tok": nt, "tps": tps, "text": text}
        print(label, mode, "nt=", nt, "tps=", tps, "text=", repr(text[:240]), flush=True)

Path("D:/Fastel/training/prose_speed_recheck.json").write_text(
    json.dumps(out, ensure_ascii=False, indent=2), encoding="utf-8"
)
