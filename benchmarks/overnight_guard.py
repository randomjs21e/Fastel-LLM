"""Keep-awake during overnight Fastel pipeline; shut down PC on sentinel or hard cap.

Holds SetThreadExecutionState so idle sleep never interrupts training.
Restores lid-close sleep setting before issuing shutdown.
"""
import ctypes
import os
import subprocess
import time
from datetime import datetime

ES_CONTINUOUS = 0x80000000
ES_SYSTEM_REQUIRED = 0x00000001
ES_AWAYMODE_REQUIRED = 0x00000040

SENTINEL = r"D:\Fastel\overnight_shutdown.flag"
LOG = r"D:\Fastel\benchmarks\overnight_guard.log"
MAX_SECONDS = 4 * 3600


def log(msg):
    with open(LOG, "a", encoding="utf-8") as f:
        f.write(f"{datetime.now().isoformat(timespec='seconds')} {msg}\n")


def lid_action(value):
    for flag in ("-setacvalueindex", "-setdcvalueindex"):
        subprocess.run(["powercfg", flag, "SCHEME_CURRENT", "SUB_BUTTONS", "LIDACTION", str(value)],
                       capture_output=True)
    subprocess.run(["powercfg", "-setactive", "SCHEME_CURRENT"], capture_output=True)


def main():
    kernel32 = ctypes.windll.kernel32
    lid_action(0)
    log("guard started; keep-awake active, lid action disabled")
    start = time.time()
    try:
        while time.time() - start < MAX_SECONDS:
            kernel32.SetThreadExecutionState(ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_AWAYMODE_REQUIRED)
            if os.path.exists(SENTINEL):
                log("sentinel found -> shutting down")
                break
            time.sleep(30)
        else:
            log("max time reached -> shutting down")
    finally:
        try:
            lid_action(1)
            kernel32.SetThreadExecutionState(ES_CONTINUOUS)
        finally:
            subprocess.run(["shutdown", "/s", "/t", "45", "/c", "Fastel overnight work finished"])


if __name__ == "__main__":
    main()
