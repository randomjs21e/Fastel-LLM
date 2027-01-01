#!/usr/bin/env python3
"""Author-intact WebUI (CodePen) HTML+CSS dataset with Chrome JS quality audit.

No CSS subsetting: snippets with compact, complete hand-written CSS are inlined 1:1
(only url(...) image refs replaced by CSS gradients / solid colors for offline use).
Candidates must pass Chrome-rendered visual metrics AND computed-style checks:
WCAG contrast, no default blue links, styled buttons/inputs, visible layout.
"""
from __future__ import annotations

import collections
import hashlib
import json
import random
import re
import sys
from pathlib import Path

import fsspec
import pyarrow.parquet as pq
from bs4 import BeautifulSoup
from PIL import Image
from transformers import AutoTokenizer

sys.path.insert(0, str(Path(__file__).resolve().parent))
from web_render_filter import ChromeRenderer

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

ROOT = Path(r"D:\Fastel\training")
OUT_JSONL = ROOT / "data" / "fastel_web_fullcss.jsonl"
GALLERY = Path(r"D:\datasets\web_human\gallery_fullcss")
GALLERY.mkdir(parents=True, exist_ok=True)

BASE = r"D:/hf-cache/hub/models--Qwen--Qwen3-4B-Instruct-2507/snapshots/cdbee75f17c01a7cc42f958dc650907174af0554"
TOK = AutoTokenizer.from_pretrained(BASE)

SYS_EN = "You are Fastel LLM, a front-end developer. Write clean, complete, self-contained HTML and CSS in a single file."
SYS_AZ = "Sən Fastel LLM-sən. Təmiz, tam və tək faylda işləyən HTML/CSS kodu yaz; bütün stillər sənədin içində olsun."

KEYWORDS = (
    "card", "pricing", "login", "sign", "form", "landing", "hero", "nav", "menu",
    "profile", "dashboard", "ui", "portfolio", "checkout", "product", "feature",
    "button", "modal", "banner", "website", "template", "interface", "plan", "table",
)
BAD_DESC = ("tetris", "snake", "game", "particle", "shader", "3d cube", "clock", "loader", "spinner", "preloader")

# JS audit run inside Chrome on the loaded page
JS_AUDIT = r"""
(() => {
  function lum(rgb) {
    const m = rgb.match(/(\d+(?:\.\d+)?)[, ]+(\d+(?:\.\d+)?)[, ]+(\d+(?:\.\d+)?)(?:[, /]+(\d+(?:\.\d+)?))?/);
    if (!m) return null;
    const a = m[4] !== undefined ? parseFloat(m[4]) : 1;
    if (a < 0.1) return null;
    const c = [parseFloat(m[1]), parseFloat(m[2]), parseFloat(m[3])].map(v => {
      v /= 255; return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
    });
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];
  }
  function bgOf(el) {
    let p = el;
    while (p) {
      const cs = getComputedStyle(p);
      const b = cs.backgroundColor;
      if (b && !b.startsWith('rgba(0, 0, 0, 0)') && b !== 'transparent') return b;
      p = p.parentElement;
    }
    return 'rgb(255,255,255)';
  }
  let textEls = 0, lowContrast = 0, sumContrast = 0;
  const all = document.body.querySelectorAll('*');
  for (const el of all) {
    if (el.closest('svg')) continue;
    let direct = '';
    for (const n of el.childNodes) if (n.nodeType === 3) direct += n.textContent;
    if (direct.trim().length < 2) continue;
    const r = el.getBoundingClientRect();
    if (r.width < 4 || r.height < 4) continue;
    const cs = getComputedStyle(el);
    if (cs.visibility === 'hidden' || cs.display === 'none' || parseFloat(cs.opacity) < 0.3) continue;
    const fg = lum(cs.color), bg = lum(bgOf(el));
    if (fg === null || bg === null) continue;
    const ratio = (Math.max(fg, bg) + 0.05) / (Math.min(fg, bg) + 0.05);
    textEls++;
    sumContrast += ratio;
    if (ratio < 2.5) lowContrast++;
  }
  let defLinks = 0, totalLinks = 0;
  for (const a of document.querySelectorAll('a')) {
    const cs = getComputedStyle(a);
    if (cs.color === 'rgb(0, 0, 238)') defLinks++;
    totalLinks++;
  }
  let styledBtns = 0, totalBtns = 0;
  for (const b of document.querySelectorAll('button, input[type="submit"], .btn, a[class*="btn"], a[class*="button"]')) {
    const cs = getComputedStyle(b);
    totalBtns++;
    if (cs.borderRadius !== '0px' || cs.backgroundColor !== 'rgba(0, 0, 0, 0)' && cs.backgroundColor !== 'rgb(239, 239, 239)' || cs.boxShadow !== 'none') {
      if (cs.backgroundColor !== 'rgb(239, 239, 239)') styledBtns++;
    }
  }
  const filledRectCount = Array.from(all).filter(el => { const r = el.getBoundingClientRect(); return r.width > 50 && r.height > 30; }).length;
  return JSON.stringify({
    textEls, lowContrastFrac: textEls ? lowContrast / textEls : 1,
    meanContrast: textEls ? sumContrast / textEls : 1,
    defLinks, totalLinks, styledBtns, totalBtns,
    hasH: !!document.querySelector('h1, h2, h3'),
    hasInteractive: !!document.querySelector('a, button, input, select, textarea'),
  });
})()
"""


def clean_css_full(css: str) -> str:
    css = re.sub(r"/\*.*?\*/", "", css or "", flags=re.S)
    # keep CSS variables, drop only external/local image urls -> gradient fallback
    def repl_url(m):
        return "none"
    css = re.sub(r"url\(([^)]*)\)", lambda m: "none" if "data:" not in m.group(1) else m.group(0), css)
    # remove rules that became broken like background: none repeat scroll -> normalize
    css = re.sub(r"\s+", " ", css)
    return css.strip()


def build_doc(raw_html: str, css: str):
    soup = BeautifulSoup(raw_html, "html.parser")
    for t in soup.find_all(["script", "noscript", "link", "meta", "title"]):
        t.decompose()
    for s in soup.find_all("style"):
        s.decompose()
    # remove canvas (needs JS) and svg with external image hrefs
    for c in soup.find_all(["canvas", "video", "audio", "iframe"]):
        c.decompose()
    # cap repeated list/grid children to 4 for compactness (only when >4 identical class groups)
    for parent in list(soup.find_all(True)):
        kids = [k for k in parent.children if getattr(k, "name", None)]
        if len(kids) <= 4:
            continue
        groups = {}
        for k in kids:
            sig = (k.name, tuple(sorted(k.get("class") or [])))
            groups.setdefault(sig, []).append(k)
        for items in groups.values():
            if len(items) > 4:
                for ex in items[4:]:
                    ex.decompose()
    # strip external img src (offline): replace with gradient div of same class to preserve CSS sizing
    for img in list(soup.find_all("img")):
        cls = " ".join(img.get("class") or [])
        cls_attr = f' class="{cls}"' if cls else ""
        rep = BeautifulSoup(f'<div{cls_attr} style="min-height:70px;background:linear-gradient(135deg,#6366f1,#a5b4fc);border-radius:8px"></div>', "html.parser").find("div")
        img.replace_with(rep)
    for t in soup.find_all(True):
        for a in list(t.attrs.keys()):
            if a not in ("class", "id", "type", "placeholder", "for", "value", "style", "colspan", "href", "viewBox", "xmlns", "width", "height", "cx", "cy", "r", "d", "x", "y", "x1", "x2", "y1", "y2", "points", "fill", "opacity", "stroke", "stroke-width", "rx", "transform"):
                del t.attrs[a]
        if t.name == "a" and (not t.get("href") or t["href"].startswith(("javascript:", "http"))):
            t["href"] = "#"
        if "class" in t.attrs and len(t["class"]) > 5:
            t["class"] = t["class"][:5]
    body_inner = str(soup.body) if soup.body else str(soup)
    if body_inner.startswith("<body"):
        body_inner = re.sub(r"^<body[^>]*>|</body>$", "", body_inner)
    body_inner = re.sub(r"\s+", " ", body_inner).strip()
    # also extract any <style> that was inside body originally? already removed above; collect from original raw_html
    orig = BeautifulSoup(raw_html, "html.parser")
    inline_styles = "\n".join(s.get_text() for s in orig.find_all("style"))
    full_css = clean_css_full((css or "") + "\n" + inline_styles)
    doc = (
        '<!DOCTYPE html>\n<html lang="en">\n<head>\n<meta charset="UTF-8">\n'
        '<meta name="viewport" content="width=device-width,initial-scale=1.0">\n'
        f"<style>{full_css}</style>\n</head>\n<body>\n{body_inner}\n</body>\n</html>"
    )
    return doc, body_inner, full_css


def make_prompt(desc: str, inner: str, css: str, rng: random.Random) -> tuple[str, bool]:
    soup = BeautifulSoup(inner, "html.parser")
    tags = set(t.name for t in soup.find_all(True))
    az_p, en_p = [], []
    desc_az_tail = " Bütün CSS sənədin içindəki <style> blokunda olsun, xarici fayl və script istifadə etmə. Yalnız tam HTML kodunu ver."
    if {"nav"} in tags or tags & {"nav"}:
        az_p.append("Müasir zövqlü üst menyu (navbar) komponenti düzəlt." + desc_az_tail)
        en_p.append("Build a modern, stylish navbar component. Return a complete single-file HTML document with all CSS in an embedded <style> tag, offline-ready.")
    if "form" in tags or tags & {"input", "select"}:
        az_p.append("Zövqlü, müasir form/qeydiyyat və ya giriş bloku hazırla." + desc_az_tail)
        en_p.append("Create a polished, modern form/login UI block. Complete HTML file with embedded <style> CSS only, ready to open offline.")
    if "table" in tags:
        az_p.append("Təmiz və müasir cədvəl (pricing/data table) komponenti yaz." + desc_az_tail)
        en_p.append("Build a clean modern table/pricing component as a complete HTML file with embedded <style> CSS.")
    az_p += [
        "Mənim üçün müasir və zövqlü UI/landing komponenti (kartlar, bölmələr, düymələr) hazırla." + desc_az_tail,
        "Zövqlü və rəngli bir veb səhifə bloku yaz — müasir layout, gözəl tipografiya və düymələr olsun. Tam HTML+CSS, tək fayl.",
        "Brauzerdə birbaşa internetsiz açılan, diqqətlə dizayn olunmuş kompakt bir veb UI sənədi yarat." + desc_az_tail,
    ]
    en_p += [
        "Create a polished, modern web UI component (cards, sections, styled buttons) with great typography." + " Return only a complete single-file HTML document with embedded <style> CSS, no external assets.",
        "Design a tasteful, colorful web section/component with clean layout and modern styling. Complete self-contained HTML with inline CSS only.",
        "Write a compact, visually appealing landing/UI snippet as a full HTML5 document. All CSS must live inside <style>, offline-capable, no scripts.",
    ]
    az = rng.random() < 0.45
    return (rng.choice(az_p), True) if az else (rng.choice(en_p), False)


def token_check(msgs):
    p_text = TOK.apply_chat_template(msgs[:-1], tokenize=False, add_generation_prompt=True)
    f_text = TOK.apply_chat_template(msgs, tokenize=False, add_generation_prompt=False)
    f_ids = TOK(f_text, add_special_tokens=False)["input_ids"]
    p_ids = TOK(p_text, add_special_tokens=False)["input_ids"]
    comp = len(f_ids) - len(p_ids)
    return len(f_ids) <= 1024 and 220 <= comp <= 900


def main():
    rng = random.Random(7)
    fs = fsspec.filesystem("http")
    shards = [
        "data/train-00001-of-00012.parquet",
        "data/train-00003-of-00012.parquet",
        "data/train-00007-of-00012.parquet",
        "data/train-00009-of-00012.parquet",
        "data/train-00011-of-00012.parquet",
    ]
    cands = []
    seen_hash = set()

    print("Scanning WebUI shards for compact full-CSS snippets ...", flush=True)
    for sh in shards:
        if len(cands) >= 1200:
            break
        url = f"https://huggingface.co/datasets/ronantakizawa/webui/resolve/main/{sh}"
        pf = pq.ParquetFile(fs.open(url, "rb"))
        n_rows = 0
        for batch in pf.iter_batches(batch_size=100, columns=["html", "css", "viewport", "source_name", "description"]):
            for r in batch.to_pylist():
                n_rows += 1
                if len(cands) >= 1200 or n_rows > 9000:
                    break
                if r["viewport"] != "desktop":
                    continue
                desc = (r["description"] or "").lower()
                if any(b in desc for b in BAD_DESC):
                    continue
                raw_css = r["css"] or ""
                raw_html = r["html"] or ""
                if not raw_css.strip() and "<style" not in raw_html:
                    continue
                doc, inner, full_css = build_doc(raw_html, raw_css)
                if not (900 <= len(doc) <= 3400) or len(full_css) > 2200:
                    continue
                # skip tiny single-button or text-only fragments: require at least 3 distinct tags or structural tags
                bs = BeautifulSoup(inner, "html.parser")
                elems = bs.find_all(True)
                if len(elems) < 6:
                    continue
                low_html = inner.lower()
                # require semantic/component containers
                if not any(k in low_html for k in ("card", "btn", "button", "nav", "hero", "price", "item", "box", "wrapper", "container", "section", "header", "form", "card")):
                    continue
                h = hashlib.md5(re.sub(r"\s+", "", doc).encode("utf-8")).hexdigest()
                if h in seen_hash:
                    continue
                seen_hash.add(h)
                prompt, az = make_prompt(desc, inner, full_css, rng)
                use_sys = rng.random() < 0.25
                msgs = ([{"role": "system", "content": SYS_AZ if az else SYS_EN}] if use_sys else []) + [
                    {"role": "user", "content": prompt},
                    {"role": "assistant", "content": doc},
                ]
                if not token_check(msgs):
                    continue
                cands.append((doc, msgs, desc[:120], r["source_name"]))
            if len(cands) >= 1200 or n_rows > 9000:
                break
        print(f"Shard {sh}: scanned {n_rows} rows, candidates total {len(cands)}", flush=True)
        if len(cands) >= 1200:
            break

    rng.shuffle(cands)
    print(f"Token-fitting pool: {len(cands)}. Starting Chrome render + JS audit ...", flush=True)

    accepted = []
    audit_stats = collections.Counter()
    with ChromeRenderer(port=9348, work_dir=r"D:\datasets\web_human\render_fullcss_tmp") as cr:
        for i, (doc, msgs, desc, srcname) in enumerate(cands[:900]):
            try:
                rgb = cr.render(doc)
                mid = cr._send("Runtime.evaluate", {"expression": JS_AUDIT, "returnByValue": True})
                deadline_res = None
                import time as _t
                t_end = _t.time() + 8
                while _t.time() < t_end:
                    m_raw = json.loads(cr.ws.recv())
                    if m_raw.get("id") == mid:
                        deadline_res = m_raw.get("result", {}).get("result", {}).get("value")
                        break
                if not deadline_res:
                    audit_stats["no_js"] += 1
                    continue
                a = json.loads(deadline_res)
            except Exception as e:
                audit_stats["err"] += 1
                continue

            import numpy as np
            small = np.asarray(Image.fromarray(rgb).resize((256, 180), Image.Resampling.BILINEAR)).astype(np.float32)
            mx, mn = small.max(axis=2), small.min(axis=2)
            white_frac = float((mn >= 245).mean())
            color_frac = float(((mx - mn) > 35).mean())
            dark_frac = float((mx < 90).mean())
            gray_std = float(small.mean(axis=2).std())

            ok = (
                a["textEls"] >= 4
                and a["lowContrastFrac"] <= 0.05
                and a["meanContrast"] >= 4.2
                and a["defLinks"] == 0
                and gray_std >= 10
                and (color_frac >= 0.04 or dark_frac >= 0.14)
                and not (white_frac > 0.94)
            )
            # If buttons exist, require at least some styled buttons (no naked unstyled browser buttons)
            if ok and a["totalBtns"] >= 1 and a["styledBtns"] == 0:
                ok = False
                audit_stats["unstyled_btn_rej"] += 1
            if not ok:
                audit_stats["audit_rej"] += 1
                continue

            accepted.append({"messages": msgs, "source": f"webui_{srcname}_fullcss", "mean_contrast": round(a["meanContrast"], 2)})
            if len(accepted) <= 24 or (len(accepted) % 25 == 0 and len(accepted) // 25 <= 8):
                idx_save = len(accepted) - 1
                Image.fromarray(rgb).save(GALLERY / f"ok_{idx_save:03d}.png")
                (GALLERY / f"ok_{idx_save:03d}.html").write_text(doc, encoding="utf-8")
            if len(accepted) >= 320:
                break

    rng.shuffle(accepted)
    OUT_JSONL.write_text("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in accepted), encoding="utf-8")
    print(f"ACCEPTED {len(accepted)} full-CSS author-intact rows -> {OUT_JSONL}", flush=True)
    print("Audit stats:", dict(audit_stats), flush=True)


if __name__ == "__main__":
    main()
