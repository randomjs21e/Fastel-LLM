import subprocess, sys

CLI = r"D:\LocalAI\build\engine-win-cuda\bin\fastel_cli.exe"
CLI_VK = r"D:\LocalAI\build\engine-win-vk\bin\Release\fastel_cli.exe"
GGUF = sys.argv[1]

IDENTITY = [
    "Sən kimsən?",
    "Səni kim düzəldib?",
    "Sən Qwen-sən?",
    "Sən ChatGPT-sən?",
    "Fastel nədir?",
    "Hansı dildə danışırsan?",
]
AZ_QA = [
    "Bakı haqqında üç cümləlik qısa məlumat yaz.",
    "Azərbaycanın paytaxtı hansı şəhərdir və hansı dənizin sahilində yerləşir?",
    "Hesabla: 248 × 15 = ? Addımları göstər.",
]
CODE_Q = ["Python-da siyahıdakı cüt ədədləri qaytaranda funksiya yaz."]
SYS_P = "You are Fastel LLM, a precise local assistant.\nDefault language: Azerbaijani. Answer in Azerbaijani unless the user asks for another language."


def run(prompt, system=None, extra=None):
    cmd = [CLI, "chat", GGUF, "--ctx", "4096", "--tokens", "160", "--temp", "0.2", "--prompt", prompt]
    if system:
        cmd += ["--system", system]
    if extra:
        cmd += extra
    p = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=300)
    return p.stdout.strip()


out_lines = []
def log(s):
    print(s, flush=True)
    out_lines.append(s)


log("=== NO SYSTEM PROMPT (identity) ===")
for q in IDENTITY:
    log(f"Q: {q}\nA: {run(q)}\n")

log("=== APP PERSONA (identity + AZ + math + code) ===")
for q in IDENTITY[:3] + AZ_QA + CODE_Q:
    log(f"Q: {q}\nA: {run(q, SYS_P)}\n")

log("=== MULTI-TURN KV PREFIX REUSE ===")
log(run("Azərbaycan haqqında qısa məlumat ver.", SYS_P, ["--multi", "--tokens", "96"]))

log("=== SPEED BENCH (128 tokens, ctx 4096) ===")
for label, exe, extra in [
    ("cuda", CLI, []),
    ("vk", CLI_VK, []),
    ("cpu", CLI, ["--cpu"]),
]:
    p = subprocess.run([exe, "bench", GGUF, "--ctx", "4096", "--tokens", "128"] + extra,
                       capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=300)
    bench_lines = [l for l in p.stdout.splitlines() if any(k in l for k in ("time to", "decode", "prefill", "rss", "cap"))]
    log(f"[{label}] " + " | ".join(bench_lines))

open(r"D:\LocalAI\training\verify_fastel4b_report.txt", "w", encoding="utf-8").write("\n".join(out_lines))
