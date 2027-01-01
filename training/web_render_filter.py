#!/usr/bin/env python3
"""Headless Chrome CDP renderer + visual richness scoring for HTML targets.

Used only to filter/verify human-written HTML/CSS candidates so the model never
trains on unstyled, broken-asset pages. Code itself is never LLM-generated here.
"""
from __future__ import annotations

import base64
import io
import json
import shutil
import subprocess
import time
import urllib.request
from pathlib import Path

import numpy as np
import websocket
from PIL import Image

CHROME_EXE = r"C:\Program Files\Google\Chrome\Application\chrome.exe"


class ChromeRenderer:
    def __init__(self, port: int = 9333, work_dir: str = r"D:\datasets\web_human\render_tmp"):
        self.port = port
        self.work_dir = Path(work_dir)
        self.work_dir.mkdir(parents=True, exist_ok=True)
        self.user_dir = Path(r"D:\tmp\chrome-cdp-verify")
        if self.user_dir.exists():
            shutil.rmtree(self.user_dir, ignore_errors=True)
        self.proc = subprocess.Popen(
            [
                CHROME_EXE,
                "--headless=new",
                f"--remote-debugging-port={port}",
                "--disable-gpu",
                "--no-sandbox",
                "--disable-dev-shm-usage",
                "--no-first-run",
                "--no-default-browser-check",
                "--hide-scrollbars",
                f"--user-data-dir={self.user_dir}",
                "--window-size=1280,900",
                "about:blank",
            ],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        ws_url = None
        deadline = time.time() + 25
        while time.time() < deadline:
            try:
                with urllib.request.urlopen(f"http://127.0.0.1:{self.port}/json/list", timeout=3) as r:
                    targets = json.loads(r.read())
                for t in targets:
                    if t.get("type") == "page" and t.get("webSocketDebuggerUrl"):
                        ws_url = t["webSocketDebuggerUrl"]
                        break
                if ws_url:
                    break
            except Exception:
                pass
            time.sleep(0.4)
        if not ws_url:
            self.close()
            raise RuntimeError("Chrome CDP endpoint not ready")
        self.ws = websocket.create_connection(ws_url, timeout=15, suppress_origin=True)
        self._id = 0
        self._cmd("Page.enable")
        self._cmd(
            "Emulation.setDeviceMetricsOverride",
            {"width": 1280, "height": 900, "deviceScaleFactor": 1, "mobile": False},
        )
        self._counter = 0

    def _send(self, method: str, params: dict | None = None) -> int:
        self._id += 1
        self.ws.send(json.dumps({"id": self._id, "method": method, "params": params or {}}))
        return self._id

    def _cmd(self, method: str, params: dict | None = None):
        mid = self._send(method, params)
        deadline = time.time() + 15
        while time.time() < deadline:
            msg = json.loads(self.ws.recv())
            if msg.get("id") == mid:
                if "error" in msg:
                    raise RuntimeError(msg["error"])
                return msg.get("result", {})
        raise TimeoutError(method)

    def render(self, html_text: str, save_png: Path | None = None) -> np.ndarray:
        self._counter += 1
        p = self.work_dir / f"cand_{self._counter % 64}.html"
        p.write_text(html_text, encoding="utf-8")
        # drain stale events
        self.ws.settimeout(0.05)
        try:
            while True:
                self.ws.recv()
        except Exception:
            pass
        self.ws.settimeout(12)

        mid = self._send("Page.navigate", {"url": p.as_uri() + f"?v={self._counter}"})
        deadline = time.time() + 8
        loaded = False
        while time.time() < deadline and not loaded:
            try:
                msg = json.loads(self.ws.recv())
            except Exception:
                break
            if msg.get("method") == "Page.loadEventFired":
                loaded = True
        res = self._cmd("Page.captureScreenshot", {"format": "jpeg", "quality": 80, "fromSurface": True})
        raw = base64.b64decode(res["data"])
        img = Image.open(io.BytesIO(raw)).convert("RGB")
        if save_png is not None:
            img.save(save_png)
        return np.asarray(img)

    def close(self):
        try:
            self.ws.close()
        except Exception:
            pass
        try:
            self.proc.terminate()
            self.proc.wait(timeout=5)
        except Exception:
            try:
                self.proc.kill()
            except Exception:
                pass

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.close()


def visual_metrics(rgb: np.ndarray) -> dict:
    small = np.asarray(Image.fromarray(rgb).resize((256, 180), Image.Resampling.BILINEAR)).astype(np.float32)
    mx = small.max(axis=2)
    mn = small.min(axis=2)
    gray = small.mean(axis=2)
    white_frac = float((mn >= 245).mean())
    color_frac = float(((mx - mn) > 35).mean())
    tinted_bg = float(((mx < 245) & ((mx - mn) > 12)).mean())
    dark_frac = float((mx < 90).mean())
    q = ((small // 32).astype(np.int32))
    keys = q[..., 0] * 64 + q[..., 1] * 8 + q[..., 2]
    n_colors = int(np.unique(keys).size)
    gray_std = float(gray.std())
    return {
        "white_frac": round(white_frac, 3),
        "color_frac": round(color_frac, 3),
        "tinted_bg": round(tinted_bg, 3),
        "dark_frac": round(dark_frac, 3),
        "n_colors": n_colors,
        "gray_std": round(gray_std, 1),
    }


def is_visually_styled(m: dict) -> bool:
    if m["n_colors"] < 14 or m["gray_std"] < 7.5:
        return False
    if m["white_frac"] > 0.86:
        return False
    return (m["color_frac"] >= 0.03) or (m["tinted_bg"] >= 0.09) or (m["dark_frac"] >= 0.22)
