#!/usr/bin/env python3
"""Compact, render-verified, human-written HTML/CSS web SFT dataset (v4).

Key properties:
- CSS rules selected by actual DOM matching (soupsieve .select()), not regex heuristics.
- Bootstrap/CSS variables resolved to concrete values; vendor prefixes & pseudo rules stripped.
- External/local photos replaced by compact flat-design inline SVG art in the template's palette,
  and url() backgrounds replaced by theme gradients -> 100% offline self-contained targets.
- Every sample renders in headless Chrome and passes a visual styling gate.
"""
from __future__ import annotations

import collections
import hashlib
import json
import random
import re
import sys
from pathlib import Path

from bs4 import BeautifulSoup
from transformers import AutoTokenizer

sys.path.insert(0, str(Path(__file__).resolve().parent))
from web_render_filter import ChromeRenderer, is_visually_styled, visual_metrics

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

ROOT = Path(r"D:\Fastel\training")
OUT_JSONL = ROOT / "data" / "fastel_web_sft_v4.jsonl"
GALLERY = Path(r"D:\datasets\web_human\render_gallery_v4c")
GALLERY.mkdir(parents=True, exist_ok=True)
RAW_BASE = Path(r"D:\datasets\web_human\raw")

BASE = r"D:/hf-cache/hub/models--Qwen--Qwen3-4B-Instruct-2507/snapshots/cdbee75f17c01a7cc42f958dc650907174af0554"
TOK = AutoTokenizer.from_pretrained(BASE)

MAX_COMP_TOK = 880
MIN_COMP_TOK = 180
MAX_FULL_TOK = 1024

SYS_EN = "You are Fastel LLM, a front-end developer. Write clean, complete, self-contained HTML and CSS in a single file."
SYS_AZ = "Sən Fastel LLM-sən. Təmiz, tam və tək faylda işləyən HTML/CSS kodu yaz; bütün stillər sənədin içində olsun."

BASE_RESET = "*{box-sizing:border-box}body{margin:0;font-family:system-ui,-apple-system,sans-serif;line-height:1.5}"

KEEP_CSS_PROPS = {
    "display", "position", "width", "max-width", "min-width", "min-height", "height",
    "margin", "margin-top", "margin-right", "margin-bottom", "margin-left",
    "padding", "padding-top", "padding-right", "padding-bottom", "padding-left",
    "flex", "flex-direction", "flex-wrap", "flex-grow", "flex-shrink", "flex-basis",
    "align-items", "align-content", "align-self", "justify-content", "order", "gap",
    "grid-template-columns", "grid-template-rows", "grid-column", "grid-row",
    "float", "clear", "overflow", "box-sizing",
    "background", "background-color", "color",
    "font-family", "font-size", "font-weight", "font-style", "line-height",
    "letter-spacing", "text-align", "text-transform", "text-decoration",
    "border", "border-top", "border-bottom", "border-left", "border-right",
    "border-radius", "box-shadow", "opacity", "vertical-align", "list-style", "cursor",
}


def short_hex(h: str) -> str:
    if len(h) == 7 and h[1] == h[2] and h[3] == h[4] and h[5] == h[6]:
        return "#" + h[1] + h[3] + h[5]
    return h.lower()


def parse_root_vars(css: str) -> dict:
    vmap = {}
    for m in re.finditer(r":root[^{]*\{([^}]*)\}", css):
        for decl in m.group(1).split(";"):
            if ":" in decl:
                k, v = decl.split(":", 1)
                k, v = k.strip(), v.strip()
                if k.startswith("--") and "url(" not in v and len(v) < 60:
                    vmap[k] = v
    # resolve chained vars
    for _ in range(3):
        for k, v in list(vmap.items()):
            for vk, vv in vmap.items():
                if f"var({vk})" in v:
                    v = v.replace(f"var({vk})", vv)
            vmap[k] = v
    return vmap


def resolve_vars(v: str, vmap: dict) -> str:
    # resolve var(--name, fallback) using fallback if missing
    def sub_one(m):
        inner = m.group(1)
        if "," in inner:
            name, fb = inner.split(",", 1)
            return vmap.get(name.strip(), fb.strip())
        return vmap.get(inner.strip(), "")
    for _ in range(4):
        if "var(" not in v:
            break
        v2 = re.sub(r"var\(([^()]+)\)", sub_one, v)
        if v2 == v:
            break
        v = v2
    if "var(" in v or "calc( *" in v or "* )" in v or "calc(- *" in v:
        return ""
    return v


def cap_em(v: str, max_em: float) -> str:
    def repl(m):
        val = float(m.group(1))
        unit = m.group(2)
        em_val = val if unit in ("em", "rem") else val / 16.0
        if em_val > max_em:
            return f"{max_em:g}em"
        return m.group(0)
    return re.sub(r"\b(\d+(?:\.\d+)?)(px|em|rem)\b", repl, v)


def clean_css_val(k: str, v: str, vmap: dict, theme: tuple[str, str, str]) -> str:
    v = v.strip().replace("!important", "").strip()
    if k == "position" and v in ("fixed", "sticky"):
        v = "relative"
    if k.startswith("-") or k not in KEEP_CSS_PROPS:
        return ""
    if v.startswith("-") or not v:
        return ""
    v = resolve_vars(v, vmap)
    if "url(" in v and k in ("background", "background-color"):
        v = f"linear-gradient(135deg,{theme[2]},{theme[0]})"
    if not v or len(v) > 90 or "url(" in v:
        return ""
    if k in ("padding", "padding-top", "padding-bottom") and "em" in v or (k.startswith("padding") and "rem" in v):
        v = cap_em(v, 3.2)
    if k in ("margin-top", "margin-bottom") or (k == "margin" and "em" in v):
        v = cap_em(v, 2.5)
    if k == "font-size" and ("em" in v or "rem" in v):
        v = cap_em(v, 3.0)
    if k == "font-weight":
        m = re.match(r"^(\d{3})", v)
        if m:
            v = m.group(1)
    if k in ("background", "background-color") and "gradient" not in v and "url(" not in v:
        m = re.search(r"#[0-9a-fA-F]{3,8}|rgba?\([^)]+\)|[a-zA-Z]+", v)
        if m:
            v = m.group(0)
        else:
            return ""
    v = re.sub(r"#([0-9a-fA-F]{6})\b", lambda m: short_hex(m.group(0)), v)
    v = re.sub(r"\s*,\s*", ",", v)
    v = re.sub(r"\b0(?:px|em|rem)\b", "0", v)
    v = re.sub(r"\b0\.(\d)", r".\1", v)
    v = v.replace("  ", " ").strip()
    if k == "font-family":
        fam = v.split(",")[0].replace('"', "").replace("'", "").strip()
        fb = "serif" if fam.lower() in ("georgia", "garamond", "merriweather", "playfair display", "lora", "times new roman", "pt serif", "roboto slab") else "sans-serif"
        v = fam if fam.lower() in ("serif", "sans-serif", "monospace") else (f'"{fam}",{fb}' if " " in fam else f"{fam},{fb}")
    return v


def parse_css_blocks(text: str):
    i, n = 0, len(text)
    while i < n:
        b = text.find("{", i)
        if b == -1:
            break
        pre = text[i:b].strip()
        depth, j = 1, b + 1
        while j < n and depth > 0:
            if text[j] == "{":
                depth += 1
            elif text[j] == "}":
                depth -= 1
            j += 1
        body = text[b + 1 : j - 1]
        i = j
        if not pre:
            continue
        if pre.startswith("@"):
            p_low = pre.lower()
            if "@media" in p_low and ("min-width" in p_low or "only screen" in p_low) and "max-width" not in p_low and "prefers-" not in p_low and "print" not in p_low:
                yield from parse_css_blocks(body)
            continue
        yield pre, body


def simplify_selector(s: str) -> str | None:
    s = s.strip()
    if not s or "@" in s or "{" in s:
        return None
    s = re.sub(r":not\([^)]*\)", "", s)
    if ":" in s:
        # drop interactive/state pseudo selectors to keep CSS clean and reusable
        if re.search(r":(hover|active|focus|disabled|visited|checked|before|after|nth|first-child|last-child|not|is|where)", s):
            return None
        s = re.sub(r":{1,2}[a-zA-Z-]+(\([^)]*\))?", "", s)
    s = re.sub(r"\[[^\]]*\]", "", s)
    s = re.sub(r"\s*([>+~])\s*", " ", s)
    parts = [p.strip() for p in re.split(r"\s+", s) if p.strip()]
    if not parts:
        return None
    parts = [p for p in parts if p != "*"] or ["*"]
    simp = " ".join(parts[-2:]) if len(parts) > 1 else parts[0]
    if len(simp) > 42 or "*" == simp:
        return None
    return simp


def cap_repeated_children(soup: BeautifulSoup, max_per_group: int = 3):
    for parent in list(soup.find_all(True)):
        kids = [c for c in parent.children if getattr(c, "name", None)]
        if len(kids) <= max_per_group:
            continue
        groups = {}
        for k in kids:
            sig = (k.name, tuple(sorted((k.get("class") or [])[:2])))
            groups.setdefault(sig, []).append(k)
        for items in groups.values():
            if len(items) > max_per_group:
                for extra in items[max_per_group:]:
                    extra.decompose()


def extract_theme(css: str) -> tuple[str, str, str]:
    hexes = re.findall(r"#[0-9a-fA-F]{6}\b", css.lower())
    cnt = collections.Counter(hexes)

    def sat(h):
        r, g, b = int(h[1:3], 16), int(h[3:5], 16), int(h[5:7], 16)
        return max(r, g, b) - min(r, g, b)

    vivid = [h for h, _ in cnt.most_common(40) if sat(h) > 40]
    darks = [h for h, _ in cnt.most_common(40) if max(int(h[1:3], 16), int(h[3:5], 16), int(h[5:7], 16)) < 110]
    accent = vivid[0] if vivid else "#4f46e5"
    accent2 = vivid[1] if len(vivid) > 1 else accent
    dark = darks[0] if darks else "#1e293b"
    return accent, accent2, dark


SVG_VARIANTS = [
    '<svg viewBox="0 0 320 180" xmlns="http://www.w3.org/2000/svg" style="width:100%;height:auto;display:block"><rect width="320" height="180" fill="{c2}" opacity=".22"/><circle cx="248" cy="48" r="34" fill="{c1}" opacity=".55"/><path d="M0 136L86 68l68 46 62-38 104 62v42H0z" fill="{c2}"/><path d="M0 156l120-50 90 40 110-22v56H0z" fill="{c1}" opacity=".45"/></svg>',
    '<svg viewBox="0 0 320 180" xmlns="http://www.w3.org/2000/svg" style="width:100%;height:auto;display:block"><rect width="320" height="180" fill="{c1}" opacity=".16"/><circle cx="92" cy="88" r="56" fill="{c1}" opacity=".65"/><circle cx="168" cy="96" r="44" fill="{c2}" opacity=".45"/><rect x="214" y="40" width="72" height="96" rx="10" fill="{c2}" opacity=".8"/></svg>',
    '<svg viewBox="0 0 320 180" xmlns="http://www.w3.org/2000/svg" style="width:100%;height:auto;display:block"><rect width="320" height="180" fill="{c2}"/><circle cx="160" cy="90" r="62" fill="{c1}" opacity=".25"/><circle cx="160" cy="90" r="42" fill="{c1}" opacity=".5"/><path d="M0 150q80-60 160 0t160 0v30H0z" fill="{c1}" opacity=".7"/></svg>',
]


def clean_fragment_html(raw_frag_html: str, theme: tuple[str, str, str], max_rep: int = 3) -> str:
    soup = BeautifulSoup(raw_frag_html, "html.parser")
    cap_repeated_children(soup, max_per_group=max_rep)
    for t in soup.find_all(["script", "noscript", "iframe", "link", "meta", "style", "canvas", "video", "audio"]):
        t.decompose()
    svg_idx = 0
    for img in list(soup.find_all("img")):
        tpl = SVG_VARIANTS[svg_idx % len(SVG_VARIANTS)]
        svg_idx += 1
        new_svg = BeautifulSoup(tpl.format(c1=theme[0], c2=theme[2]), "html.parser").find("svg")
        img.replace_with(new_svg)
    icon_n = [0]
    for i in list(soup.find_all("i")):
        cls = " ".join(i.get("class") or [])
        if not i.get_text(strip=True) and any(x in cls for x in ("fa-", "icon", "bi-", "bi ")):
            icon_svg = f'<svg viewBox="0 0 24 24" width="28" height="28" style="display:inline-block"><circle cx="12" cy="12" r="10" fill="{theme[0]}" opacity=".2"/><circle cx="12" cy="12" r="6" fill="{theme[0]}"/></svg>'
            icon_n[0] += 1
            i.replace_with(BeautifulSoup(icon_svg, "html.parser").find("svg"))
    svg_geoms = {"viewBox", "xmlns", "width", "height", "cx", "cy", "r", "d", "x", "y", "x1", "x2", "y1", "y2", "points", "fill", "opacity", "stroke", "stroke-width", "rx", "ry", "transform"}
    for t in soup.find_all(True):
        if t.name in ("svg", "path", "circle", "rect", "g", "polygon", "polyline", "line", "ellipse", "defs", "lineargradient", "stop"):
            for a in list(t.attrs.keys()):
                if a not in svg_geoms:
                    del t.attrs[a]
            continue
        for a in list(t.attrs.keys()):
            if a not in ("class", "id", "href", "type", "placeholder", "for", "value", "style", "colspan"):
                del t.attrs[a]
        if t.name == "a":
            t["href"] = "#"
        if t.get("style") and t.name not in ("svg", "rect"):
            st = ";".join(p for p in t["style"].split(";") if ":" in p and "url(" not in p)[:90]
            if st:
                t["style"] = st
            else:
                del t.attrs["style"]
        elif t.name not in ("svg", "rect") and "style" in t.attrs:
            del t.attrs["style"]
        if "class" in t.attrs and len(t["class"]) > 3:
            t["class"] = t["class"][:3]
        if "id" in t.attrs and len(t["id"]) > 22:
            del t.attrs["id"]
    out = str(soup)
    out = re.sub(r"\s+", " ", out)
    out = re.sub(r"</(div|section|header|footer|nav|ul|li|p|h[1-6]|tr|article)>", r"</\1>\n", out)
    out = re.sub(r"\n{2,}", "\n", out)
    return out.strip()


def build_compact_css(frag_soup: BeautifulSoup, all_css: str, vmap: dict, theme: tuple[str, str, str], budget: int) -> str:
    # Merge cascade properly: same simplified selector accumulates declarations in source order
    merged: dict[str, dict] = {}
    order: list[str] = []
    for pre, body in parse_css_blocks(re.sub(r"/\*.*?\*/", "", all_css, flags=re.S)):
        matched_sels = []
        for cand in pre.split(","):
            simp = simplify_selector(cand)
            if not simp:
                continue
            try:
                ok = bool(frag_soup.select(simp))
            except Exception:
                continue
            if ok and simp not in matched_sels:
                matched_sels.append(simp)
            if len(matched_sels) >= 2:
                break
        if not matched_sels:
            continue
        # custom properties declared locally on the selector itself (Bootstrap pattern)
        local_vars = dict(vmap)
        for d in body.split(";"):
            if ":" in d:
                kk, vv = d.split(":", 1)
                kk = kk.strip()
                if kk.startswith("--"):
                    local_vars[kk] = vv.strip()
        for best in matched_sels:
            if best not in merged:
                merged[best] = {}
                order.append(best)
            for d in body.split(";"):
                if ":" not in d:
                    continue
                k, v = d.split(":", 1)
                k = k.strip().lower()
                cv = clean_css_val(k, v, local_vars, theme)
                if cv:
                    merged[best][k] = cv

    def prio_of(sel: str) -> int:
        if sel.startswith("body") or sel in ("html", ":root"):
            return 0
        if "." in sel or "#" in sel:
            return 1
        return 2

    # Emit root first so body gets its theme background, then class/id, then tag selectors.
    # Budget trim drops longest rules first within tag group if over budget.
    rules = []
    for sel in order:
        if not merged[sel]:
            continue
        rs = sel + "{" + ";".join(f"{k}:{v}" for k, v in merged[sel].items()) + "}"
        if len(rs) > 210:
            continue
        rules.append((prio_of(sel), order.index(sel), len(rs), rs))

    root_rules = sorted([r for r in rules if r[0] == 0], key=lambda r: r[1])

    def impact(r):
        has_color = ("background" in r[3] or "color:" in r[3] or "box-shadow" in r[3] or "gradient" in r[3])
        has_layout = ("display:" in r[3] or "grid" in r[3] or "width:" in r[3] or "padding" in r[3])
        is_btn = any(sel in r[3].split("{")[0] for sel in (".btn", "button", ".button"))
        score = (12 if has_color else 0) + (8 if has_layout else 0) + (14 if is_btn else 0) + (4 if r[0] == 1 else 0) - min(len(r[3]) // 70, 3)
        return -score

    # Select by impact within budget, then emit in ORIGINAL cascade order so
    # .btn-primary (later in source) still overrides .btn base background.
    rest = sorted([r for r in rules if r[0] != 0], key=impact)
    used_total = sum(len(r[3]) + 1 for r in root_rules)
    picked = set(r[1] for r in root_rules)
    for r in rest:
        if used_total + r[2] + 1 <= budget:
            used_total += r[2] + 1
            picked.add(r[1])
    ordered = [r for r in sorted(rules, key=lambda r: r[1]) if r[1] in picked]
    return "\n".join(r[3] for r in ordered)


def make_doc(body_html: str, css: str, title: str) -> str:
    t = title[:60].replace("<", "").replace(">", "")
    return (
        '<!DOCTYPE html>\n<html lang="en">\n<head>\n<meta charset="UTF-8">\n'
        '<meta name="viewport" content="width=device-width,initial-scale=1.0">\n'
        f"<title>{t}</title>\n<style>{css}</style>\n</head>\n<body>\n"
        + body_html
        + "\n</body>\n</html>"
    )


def label_of(b, default_t):
    h = b.find(["h1", "h2"])
    if h and h.get_text(strip=True):
        return h.get_text(" ", strip=True)[:55]
    return (b.get("id") or default_t)[:55]


def classify_block(b, idx) -> str:
    name = (b.get("id") or "").lower() + " " + " ".join(b.get("class") or []).lower()
    if b.name == "nav" or "navbar" in name or "sidebar" in name or ("nav" in name[:14] and b.name != "header"):
        return "nav"
    if b.name == "footer":
        return "footer"
    if b.find("h1") or "banner" in name or "hero" in name or "masthead" in name:
        return "hero"
    if b.find("form") and b.find(["input", "textarea"]):
        return "form"
    if len(b.find_all(["h2", "h3"])) >= 2 or b.find_all("article") or len(b.find_all("li")) >= 2:
        return "features"
    return "section"


def extract_meta(soup: BeautifulSoup, fallback: str, theme) -> dict:
    links = []
    for a in soup.find_all("a"):
        tx = a.get_text(" ", strip=True)
        if 1 < len(tx) < 20 and tx not in links and tx.lower() not in ("#", "next", "close", "×"):
            links.append(tx)
        if len(links) >= 4:
            break
    return {
        "title": fallback,
        "links": links,
        "bg": theme[2],
        "accent": theme[0],
        "has_form": bool(soup.find("form") or soup.find("input")),
    }


def prompt_for(kind: str, meta: dict, rng: random.Random) -> tuple[str, bool]:
    t = meta["title"]
    links = meta["links"]
    nav_az = f"{', '.join(links[:4])} keçidləri olan üst menyu, " if links else ""
    c1 = meta["accent"]

    az_p, en_p = [], []
    if kind == "hero":
        az_p = [
            f'"{t}" başlığı və cəlbedici təsvir, hərəkətə keçid düyməsi olan effektli hero bölməsi hazırla. {c1} rəng tonlarına yer ver. Tam, tək fayllı HTML sənədi ver, CSS <style> içində olsun.',
            "Müasir və vizual cəlbedici hero səhifəsi düzəlt. Tam HTML5 və daxili CSS, xarici fayla ehtiyac olmasın.",
        ]
        en_p = [
            f'Design a striking hero section titled "{t}" with a bold headline, subtext and CTA button. Single self-contained HTML file with inline CSS.',
            "Build a modern, visually appealing hero landing block with clean typography and a CTA. Return only a complete HTML file with embedded CSS.",
        ]
    elif kind == "nav":
        az_p = [f"{nav_az}loqo və əlaqə düyməsi olan müasir naviqasiya paneli düzəlt. Tam HTML faylı, CSS daxili olsun."]
        en_p = [f"Build a modern navbar with logo and links ({', '.join(links[:4])}) in a complete single-file HTML document with inline CSS."]
    elif kind == "form":
        az_p = [f"{t} üçün zövqlü, müasir qeydiyyat/əlaqə forması səhifəsi yaz. Giriş sahələri və düymələr olsun, bütün CSS <style> içində, tam HTML ver."]
        en_p = [f"Create a sleek signup/contact form page for {t}. Complete standalone HTML with embedded CSS, rounded inputs and styled button."]
    elif kind == "features":
        az_p = [
            f"{t} bölməsi üçün kartlı xüsusiyyətlər/xidmətlər səhifəsi hazırla. Müasir şəbəkə (grid) düzümü və rəngli ikon/ilüstrasiyalar olsun. Tam HTML+CSS kodu ver.",
            "Kartlar və qiymət/xidmət blokları olan zövqlü bir landing bölməsi yaz. Tək faylda işləyən, daxili CSS-li HTML sənədi olsun.",
        ]
        en_p = [
            f"Build a clean feature/cards section for {t} with a modern grid layout and accent color {c1}. Return a complete single-file HTML document with embedded CSS.",
            "Create a polished multi-card features block with strong typography and cohesive colors. Complete HTML file with inline <style> only.",
        ]
    elif kind == "footer":
        az_p = [f"{t} saytı üçün keçidlər və sosial düymələr olan səliqəli altbilgi (footer) bloku düzəlt. Tam HTML sənədi, CSS daxili."]
        en_p = [f"Build a clean website footer block for {t} with navigation links and copyright. Complete HTML with inline CSS."]
    else:  # page / combo
        az_p = [
            f'"{t}" üçün {nav_az}vurğulanan giriş bölməsi və kartlar olan tam, müasir landing səhifəsi hazırla. Koyu/açıq balanslı zövqlü palitra, xarici fayla ehtiyac olmayan tək HTML faylı ver.',
            f"Mənə \"{t}\" mövzusunda tam işləyən bir ana səhifə (landing page) hazırla: menyu, hero, kartlar və altbilgi olsun. Yalnız tam HTML kodunu ver, bütün CSS daxili <style> blokunda.",
            "İnternetsiz brauzerdə birbaşa açılan, müasir dizaynlı, tam HTML+CSS sənədi yaz. Bölmələr və kartlar zövqlə düzülsün.",
        ]
        en_p = [
            f'Create a complete, modern landing page for "{t}" with navbar, hero, feature cards and footer. Return a single self-contained HTML file with all CSS embedded.',
            f"Build a polished single-page website for {t}: top navigation, bold hero, styled card grid and footer. Return only the complete HTML document with inline <style>.",
            "Write a sleek, self-contained landing page (HTML5 + embedded CSS only, no external assets) with a cohesive color palette, cards and buttons.",
        ]
    if rng.random() < 0.45:
        return rng.choice(az_p), True
    return rng.choice(en_p), False


def fits_tokens(msgs) -> tuple[bool, int]:
    p_text = TOK.apply_chat_template(msgs[:-1], tokenize=False, add_generation_prompt=True)
    f_text = TOK.apply_chat_template(msgs, tokenize=False, add_generation_prompt=False)
    f_ids = TOK(f_text, add_special_tokens=False)["input_ids"]
    p_ids = TOK(p_text, add_special_tokens=False)["input_ids"]
    comp = len(f_ids) - len(p_ids)
    if len(f_ids) > MAX_FULL_TOK or comp < MIN_COMP_TOK or comp > MAX_COMP_TOK:
        return False, comp
    return True, comp


def make_msgs(prompt: str, code: str, use_sys: bool, az: bool):
    m = []
    if use_sys:
        m.append({"role": "system", "content": SYS_AZ if az else SYS_EN})
    m.append({"role": "user", "content": prompt})
    m.append({"role": "assistant", "content": code})
    return m


def build_candidates_for_template(raw_html: str, css_txt: str, name_hint: str):
    all_css = re.sub(r"/\*.*?\*/", "", css_txt or "", flags=re.S)
    all_css = re.sub(r"\s+", " ", all_css)
    vmap = parse_root_vars(all_css)
    theme = extract_theme(all_css)
    orig = BeautifulSoup(raw_html, "html.parser")
    title = (orig.title.string.strip() if orig.title and orig.title.string else name_hint).strip()
    inline_css = "\n".join(s.get_text() for s in orig.find_all("style"))
    combined_css = all_css + "\n" + inline_css
    for s in orig.find_all(["script", "noscript", "link", "style"]):
        s.decompose()
    body = orig.body or orig
    container = orig.find(id="wrapper") or orig.find("main") or body
    top_blocks = [ch for ch in container.children if getattr(ch, "name", None) and ch.name not in ("script", "style", "noscript")]
    if len(top_blocks) == 1 and top_blocks[0].name in ("div", "main"):
        sub = [c for c in top_blocks[0].children if getattr(c, "name", None)]
        if 2 <= len(sub) <= 14:
            top_blocks = sub

    # expand oversized composite blocks (e.g. <main> full of <article>s) into sub-blocks too
    extra_blocks = []
    for b in top_blocks:
        kids = [c for c in b.children if getattr(c, "name", None)]
        if len(kids) >= 2 and len(str(b)) > 3000:
            for c in kids[:8]:
                if c.name in ("article", "section", "div") and len(str(c)) >= 350:
                    extra_blocks.append(c)
    expanded_blocks = top_blocks + extra_blocks

    raw_candidates = []  # (kind, raw_html_frag, title_label)
    for idx, b in enumerate(expanded_blocks):
        if b.name not in ("header", "nav", "section", "footer", "div", "main", "article"):
            continue
        kind = classify_block(b, idx)
        raw_candidates.append((kind, str(b), label_of(b, title)))

    # adjacent combos
    for i in range(min(len(top_blocks) - 1, 8)):
        pair = top_blocks[i : i + 2]
        kinds_in = {classify_block(x, j + i) for j, x in enumerate(pair)}
        if kinds_in & {"hero", "features", "form", "section"}:
            raw_candidates.append(("combo", "\n".join(str(x) for x in pair), title))

    # multiple compact full-page variants (3-4 compact blocks each)
    nav_b = next((b for b in expanded_blocks if classify_block(b, 0) == "nav"), None)
    hero_b = next((b for b in expanded_blocks if classify_block(b, 0) == "hero"), None)
    mid_bs = [b for i, b in enumerate(expanded_blocks) if classify_block(b, i) in ("features", "section", "form") and b is not hero_b][:5]
    foot_b = next((b for b in reversed(expanded_blocks) if classify_block(b, 0) == "footer"), None)
    page_sets = []
    if nav_b is not None and hero_b is not None and mid_bs:
        page_sets.append([nav_b, hero_b, mid_bs[0], foot_b])
        if len(mid_bs) > 1:
            page_sets.append([hero_b, mid_bs[0], mid_bs[1], foot_b])
            page_sets.append([nav_b, mid_bs[0], mid_bs[1], foot_b])
    for pbs in page_sets:
        clean_pbs = []
        for x in pbs:
            if x is not None and x not in clean_pbs:
                clean_pbs.append(x)
        if len(clean_pbs) >= 3:
            raw_candidates.append(("page", "\n".join(str(x) for x in clean_pbs), title))

    out = []
    seen = set()
    for kind, raw_frag, label in raw_candidates:
        meta_title = label if kind not in ("page", "combo") else title
        chosen = None
        for max_rep in (3, 2):
            if chosen:
                break
            inner = clean_fragment_html(raw_frag, theme, max_rep=max_rep)
            if len(inner) < 300 or len(inner) > 2600:
                continue
            key = re.sub(r"\s+", "", inner)[:260]
            if key in seen:
                continue
            seen.add(key)
            frag_for_sel = BeautifulSoup(f"<body>{inner}</body>", "html.parser")
            meta = extract_meta(BeautifulSoup(inner, "html.parser"), meta_title, theme)
            for css_budget in (1350, 1050, 780, 540):
                sub_css = build_compact_css(frag_for_sel, combined_css, vmap, theme, css_budget)
                doc = make_doc(inner, BASE_RESET + "\n" + sub_css, meta["title"])
                if len(doc) > 3500 or len(doc) < 900:
                    continue
                prompt, az = prompt_for(kind, meta, random.Random((hash((label, kind, max_rep)) & 0xFFFF) + css_budget))
                use_sys = (hash(label + kind) % 4 == 0)
                msgs = make_msgs(prompt, doc, use_sys, az)
                ok, comp = fits_tokens(msgs)
                if ok:
                    chosen = (kind, doc, msgs, comp)
                    break
        if chosen:
            out.append(chosen)
    return out


def main():
    rng = random.Random(42)
    pool = []  # (src, kind, doc, msgs, tag)
    for src_dir, label in ((RAW_BASE / "html5up", "html5up"), (RAW_BASE / "startbootstrap", "startbootstrap")):
        for d in sorted(src_dir.iterdir()):
            if not d.is_dir():
                continue
            all_h = [p for p in d.rglob("*.html") if p.name != "elements.html" or True]
            # top-level html files first, index.html first, cap 5 pages per template
            top_h = sorted({p.resolve() for p in all_h if p.parent in (d, d / "dist")}, key=lambda p: (p.name != "index.html", str(p)))
            if not top_h:
                top_h = sorted(all_h, key=lambda p: (p.name != "index.html", str(p)))[:3]
            htmls = top_h[:5]
            css_files = [p for p in d.rglob("*.css") if "font" not in p.name.lower() and "map" not in p.suffix]
            main_css = [p for p in css_files if p.name in ("main.css", "styles.css")]
            use_css = main_css or css_files[:1]
            css_txt = "\n".join(p.read_text(encoding="utf-8", errors="ignore") for p in use_css)
            for hp in htmls:
                raw_html = hp.read_text(encoding="utf-8", errors="ignore")
                sub_title = d.name if hp.name == "index.html" else f"{d.name} {hp.stem}"
                cands = build_candidates_for_template(raw_html, css_txt, sub_title)
                for kind, doc, msgs, comp in cands:
                    pool.append((label, kind, doc, msgs, f"{d.name}:{hp.stem}:{kind}"))
    rng.shuffle(pool)
    print(f"Token-fitting candidate pool: {len(pool)}", flush=True)
    cnt = collections.Counter(x[0] for x in pool)
    print("By source:", dict(cnt), flush=True)

    accepted = []
    hashes = set()
    gal = collections.Counter()
    stats = collections.Counter()

    per_tpl_kind = collections.Counter()
    with ChromeRenderer(port=9346, work_dir=r"D:\datasets\web_human\render_tmp_v4c") as cr:
        for src, kind, doc, msgs, tag in pool:
            tpl_k = ":".join(tag.split(":")[:1] + tag.split(":")[2:])
            if per_tpl_kind[tpl_k] >= 5:
                stats["cap_rej"] += 1
                continue
            code_norm = re.sub(r"\s+", "", doc)
            h = hashlib.md5(code_norm.encode("utf-8", errors="ignore")).hexdigest()
            if h in hashes:
                continue
            try:
                rgb = cr.render(doc)
            except Exception as e:
                stats["render_err"] += 1
                continue
            m = visual_metrics(rgb)
            ok_vis = (
                m["gray_std"] >= 10
                and m["n_colors"] >= 12
                and (m["color_frac"] >= 0.04 or m["tinted_bg"] >= 0.1 or m["dark_frac"] >= 0.12)
                and not (m["white_frac"] > 0.93 and m["color_frac"] < 0.05)
            )
            if not ok_vis:
                stats[f"{src}_visual_rej"] += 1
                continue
            hashes.add(h)
            per_tpl_kind[tpl_k] += 1
            accepted.append({"messages": msgs, "source": src})
            stats[f"{src}_ok"] += 1
            if gal[src] < 16:
                from PIL import Image
                Image.fromarray(rgb).save(GALLERY / f"{src}_{gal[src]}_{kind}.png")
                (GALLERY / f"{src}_{gal[src]}_{kind}.html").write_text(doc, encoding="utf-8")
                gal[src] += 1

    rng.shuffle(accepted)
    OUT_JSONL.write_text("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in accepted), encoding="utf-8")
    print(f"Accepted {len(accepted)} rows -> {OUT_JSONL}", flush=True)
    print("Stats:", dict(stats), flush=True)


if __name__ == "__main__":
    main()
