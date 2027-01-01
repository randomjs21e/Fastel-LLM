#!/usr/bin/env python3
"""Fast incremental Windows build of fastel_core.dll + fastel_cli.exe (~40s).

Why not `cmake --build`: reconfiguring engine-win-cuda regenerates build.ninja and
forces Ninja to rebuild ALL 238 ggml/llama CUDA objects (takes >1h on a laptop and
can time out under shell caps, leaving half-built nvcc processes). Since our C++
changes live in engine/src/fastel.cpp and engine/tools/fastel_cli.cpp and do NOT
touch llama.cpp/ggml sources or existing struct layouts, we reuse the exact
compiler/linker commands from `ninja -t commands` to compile only those two
translation units and relink against the existing static libs.

Backs up current binaries to build/backup_before_turbo_engine on first run and
rolls back automatically on failure. Sets MSVC 14.44 + SDK 10.0.26100.0 env
explicitly (vcvars64.bat is broken on this machine).
"""
from __future__ import annotations

import os
import shutil
import subprocess
from pathlib import Path

ROOT = Path(r"D:\Fastel")
BDIR = ROOT / "build" / "engine-win-cuda"
BINDIR = BDIR / "bin"
BKP = ROOT / "build" / "backup_before_turbo_engine"


def make_env() -> dict[str, str]:
    msvc = r"C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Tools\MSVC\14.44.35207"
    sdk = r"C:\Program Files (x86)\Windows Kits\10"
    ver = "10.0.26100.0"
    env = os.environ.copy()
    env["INCLUDE"] = ";".join([
        msvc + r"\include",
        sdk + rf"\Include\{ver}\ucrt",
        sdk + rf"\Include\{ver}\um",
        sdk + rf"\Include\{ver}\shared",
        sdk + rf"\Include\{ver}\winrt",
    ])
    env["LIB"] = ";".join([
        msvc + r"\lib\x64",
        sdk + rf"\Lib\{ver}\ucrt\x64",
        sdk + rf"\Lib\{ver}\um\x64",
    ])
    env["PATH"] = ";".join([
        msvc + r"\bin\Hostx64\x64",
        sdk + rf"\bin\{ver}\x64",
        r"D:\CUDA\v13.1\bin",
        r"C:\Program Files\CMake\bin",
        r"C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\Common7\IDE\CommonExtensions\Microsoft\CMake\Ninja",
        env.get("PATH", ""),
    ])
    return env


def ninja_commands(target: str, env: dict) -> list[str]:
    r = subprocess.run(["ninja", "-t", "commands", target], cwd=str(BDIR), env=env,
                       capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=60)
    if r.returncode != 0:
        raise SystemExit(f"ninja -t commands failed for {target}: {r.stderr}")
    return [ln.strip() for ln in r.stdout.splitlines() if ln.strip()]


def main() -> None:
    BKP.mkdir(parents=True, exist_ok=True)
    env = make_env()
    for f in ["fastel_core.dll", "fastel_cli.exe", "fastel_core.lib"]:
        src = BINDIR / f
        dst = BKP / f
        if src.exists() and not dst.exists():
            shutil.copy2(src, dst)

    fastel_cpp = ninja_commands(r"CMakeFiles\fastel_core.dir\src\fastel.cpp.obj", env)[-1]
    cli_cpp = ninja_commands(r"CMakeFiles\fastel_cli.dir\tools\fastel_cli.cpp.obj", env)[-1]
    link_dll = ninja_commands(r"bin\fastel_core.dll", env)[-1]
    link_exe = ninja_commands(r"bin\fastel_cli.exe", env)[-1]

    steps = [
        ("compile fastel.cpp", fastel_cpp),
        ("compile fastel_cli.cpp", cli_cpp),
        ("link fastel_core.dll", link_dll),
        ("link fastel_cli.exe", link_exe),
    ]
    for label, cmd in steps:
        r = subprocess.run(cmd, shell=True, cwd=str(BDIR), env=env,
                           capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=600)
        print(f"{label}: rc={r.returncode}", flush=True)
        if r.returncode != 0:
            for ln in (r.stdout + "\n" + r.stderr).splitlines():
                if "error" in ln.lower():
                    print("  ", ln[:400], flush=True)
            for f in ["fastel_core.dll", "fastel_cli.exe", "fastel_core.lib"]:
                if (BKP / f).exists():
                    shutil.copy2(BKP / f, BINDIR / f)
            raise SystemExit(f"FAILED at {label} (rolled back)")

    import ctypes
    lib = ctypes.CDLL(str(BINDIR / "fastel_core.dll"))
    assert getattr(lib, "fastel_set_draft_model", None) is not None
    print("INCREMENTAL_BUILD_OK (fastel_set_draft_model export verified)")


if __name__ == "__main__":
    main()
