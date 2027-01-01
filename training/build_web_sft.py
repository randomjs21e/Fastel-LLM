#!/usr/bin/env python3
"""Build a NON-SYNTHETIC web-design SFT dataset from real human HTML/CSS sources.

Code provenance (zero LLM-generated HTML/CSS):
  1. xcodemind/webcode2m_purified (CC-BY-4.0) - real webpages; HTML rebuilt from
     the real DOM/geometry tree (`bbox`) with shared CSS classes (compact, offline).
  2. ronantakizawa/webui (MIT) - real GitHub/CodePen/gallery HTML+CSS with real
     captions used as design briefs.
  3. HTML5 UP (CC BY 3.0, https://html5up.net/) - designer HTML templates.
  4. StartBootstrap (MIT) - human-crafted Bootstrap templates.

Only the natural-language instructions are templated (grounded in the real page
title, headings, nav links, palette and layout geometry). Every example is checked
against the real Qwen tokenizer so `train_peft.py` never truncates HTML mid-tag.
"""
from __future__ import annotations

import collections
import hashlib
import html as htmlmod
import io
import json
import random
import re
import sys
import time
import urllib.request
import zipfile
from pathlib import Path

import fsspec
import pyarrow.parquet as pq
from bs4 import BeautifulSoup, Tag
from huggingface_hub import HfApi
from transformers import AutoTokenizer

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

ROOT = Path(r"D:\Fastel\training")
OUT_JSONL = ROOT / "data" / "fastel_web_sft.jsonl"
EVAL_JSON = ROOT / "data" / "fastel_web_eval_prompts.json"
RAW_DIR = Path(r"D:\datasets\web_human\raw")
RAW_DIR.mkdir(parents=True, exist_ok=True)

BASE = r"D:/hf-cache/hub/models--Qwen--Qwen3-4B-Instruct-2507/snapshots/cdbee75f17c01a7cc42f958dc650907174af0554"
TOK = AutoTokenizer.from_pretrained(BASE)

MAX_COMP_TOK = 855
MIN_COMP_TOK = 120
MAX_FULL_TOK = 1010

SYS_EN = "You are Fastel LLM, a front-end developer. Write clean, complete, self-contained HTML and CSS in a single file."
SYS_AZ = "Sən Fastel LLM-sən. Təmiz, tam və tək faylda işləyən HTML/CSS kodu yaz; bütün stillər sənədin içində olsun."

PLACEHOLDER_IMG = (
    "data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='640' height='400'%3E"
    "%3Cdefs%3E%3ClinearGradient id='g' x1='0' y1='0' x2='1' y2='1'%3E"
    "%3Cstop offset='0' stop-color='%23e2e8f0'/%3E%3Cstop offset='1' stop-color='%23cbd5e1'/%3E"
    "%3C/linearGradient%3E%3C/defs%3E%3Crect width='100%25' height='100%25' fill='url(%23g)'/%3E%3C/svg%3E"
)

KEEP_PROPS = {
    "background", "background-color", "color", "font-size", "font-weight",
    "text-align", "line-height", "border-radius", "border", "border-top",
    "border-bottom", "border-color", "box-shadow", "padding", "padding-top",
    "padding-bottom", "padding-left", "padding-right", "letter-spacing",
    "text-transform", "opacity", "margin-top", "margin-bottom",
}

COMMON_TAGS_OK = {
    "html", "body", "*", "a", "p", "ul", "ol", "li", "img", "h1", "h2", "h3", "h4",
    "h5", "h6", "div", "span", "section", "header", "footer", "nav", "main", "input",
    "button", "label", "form", "table", "thead", "tbody", "tr", "td", "th", "i", "b", "strong",
}


def http_open_fs():
    return fsspec.filesystem("http")


def read_hf_batches(repo: str, filename: str, columns: list[str], max_rows: int, batch_size: int = 128):
    url = f"https://huggingface.co/datasets/{repo}/resolve/main/{filename}"
    pf = None
    for attempt in range(4):
        try:
            fs = http_open_fs()
            pf = pq.ParquetFile(fs.open(url, "rb"))
            break
        except Exception as e:
            print(f"  retry open {filename} ({type(e).__name__})", flush=True)
            time.sleep(3 + attempt * 3)
    if pf is None:
        return
    seen = 0
    it = pf.iter_batches(batch_size=batch_size, columns=columns)
    while seen < max_rows:
        try:
            b = next(it)
        except StopIteration:
            break
        except Exception as e:
            print(f"  batch read err {filename}: {type(e).__name__}", flush=True)
            break
        for row in b.to_pylist():
            yield row
            seen += 1
            if seen >= max_rows:
                return


def short_hex(m: re.Match) -> str:
    h = m.group(0)
    if len(h) == 7 and h[1] == h[2] and h[3] == h[4] and h[5] == h[6]:
        return "#" + h[1] + h[3] + h[5]
    return h.lower()


def clean_style(s: str | None) -> str:
    if not s:
        return ""
    out = []
    for part in s.split(";"):
        if ":" not in part:
            continue
        k, v = part.split(":", 1)
        k = k.strip().lower()
        v = v.strip().replace("!important", "").strip().replace('"', "").replace("'", "")
        if not v or len(v) > 90:
            continue
        if k == "font-family":
            fam = v.split(",")[0].strip()
            v = f"{fam},sans-serif" if fam else "sans-serif"
        elif k in ("background", "background-color", "color", "border-color", "border-top", "border-bottom"):
            v = re.sub(r"#[0-9a-fA-F]{6}\b", short_hex, v)
        if k in KEEP_PROPS:
            out.append(f"{k}:{v}")
    return ";".join(out)


def minify_css(css: str) -> str:
    css = re.sub(r"/\*.*?\*/", "", css, flags=re.S)
    css = re.sub(r"\s+", " ", css)
    css = css.replace("; }", "}").replace(" }", "}").replace("{ ", "{").replace(": ", ":")
    return css.strip()


def selector_matches(sel: str, classes: set[str], ids: set[str]) -> bool:
    sel = sel.strip()
    if not sel or sel.startswith(":") or "::" in sel and not re.search(r"\.[A-Za-z0-9_-]+", sel):
        # pseudo-only selectors like `a:hover` or `body::before` are fine if base tag ok
        pass
    for cls in re.findall(r"\.([A-Za-z0-9_-]+)", sel):
        if cls not in classes:
            return False
    for i in re.findall(r"#([A-Za-z0-9_-]+)", sel):
        if i not in ids:
            return False
    # check tag part of first compound
    first_comp = re.split(r"[\s>+~:]", sel)[0]
    m = re.match(r"^([a-zA-Z][a-zA-Z0-9]*)", first_comp)
    if m:
        tag = m.group(1).lower()
        if tag not in COMMON_TAGS_OK:
            return False
    return True


def subset_css(css: str, classes: set[str], ids: set[str], max_chars: int) -> str:
    css = minify_css(css)
    out: list[str] = []
    total = 0

    def parse_blocks(text: str, in_media: bool = False):
        nonlocal total
        i, n = 0, len(text)
        while i < n and total < max_chars:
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
            if not pre or pre.startswith("@import") or pre.startswith("@charset") or pre.startswith("@font-face"):
                continue
            if pre.startswith("@keyframes") or pre.startswith("@-webkit-keyframes") or pre.startswith("@page"):
                continue
            if pre.startswith("@media") or pre.startswith("@supports"):
                sub_css = subset_css(body, classes, ids, max(400, max_chars - total))
                if sub_css:
                    rule = f"{pre}{{{sub_css}}}"
                    if total + len(rule) < max_chars:
                        out.append(rule)
                        total += len(rule)
                continue
            if pre.startswith("@"):
                continue
            kept = [s.strip() for s in pre.split(",") if selector_matches(s, classes, ids)]
            if kept:
                rule = ",".join(kept) + "{" + body.strip() + "}"
                if total + len(rule) < max_chars:
                    out.append(rule)
                    total += len(rule)

    parse_blocks(css)
    return "\n".join(out)


def html_classes_ids(soup: BeautifulSoup):
    classes, ids = set(), set()
    for t in soup.find_all(True):
        for c in t.get("class") or []:
            classes.add(c)
        if t.get("id"):
            ids.add(t["id"])
    return classes, ids


def clean_soup_dom(soup: BeautifulSoup):
    for t in soup.find_all(["script", "noscript", "iframe", "link", "meta"]):
        t.decompose()
    for svg in soup.find_all("svg"):
        svg.decompose()
    for t in soup.find_all(True):
        attrs = list(t.attrs.keys())
        for a in attrs:
            if a not in ("class", "id", "href", "type", "placeholder", "value", "for", "style", "colspan", "rowspan", "src", "alt"):
                del t.attrs[a]
        if "style" in t.attrs:
            st = clean_style(" ".join(t["style"]) if isinstance(t["style"], list) else str(t["style"]))
            if st:
                t["style"] = st
            else:
                del t["style"]
        if t.name == "a":
            t["href"] = "#"
        if t.name == "img":
            src = t.get("src", "")
            if not src or (src.startswith("data:") and len(src) > 300):
                t["src"] = PLACEHOLDER_IMG
            if "alt" not in t.attrs:
                t["alt"] = ""
    return soup


def serialize_doc(body_html: str, css: str, title: str = "", extra_head_style: str = "") -> str:
    t = htmlmod.escape((title or "Web page")[:80])
    style = minify_css(css)
    doc = (
        "<!DOCTYPE html>\n<html lang=\"en\">\n<head>\n<meta charset=\"UTF-8\">\n"
        "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\">\n"
        f"<title>{t}</title>\n<style>{style}</style>\n</head>\n<body>\n"
        + body_html.strip()
        + "\n</body>\n</html>"
    )
    return doc


# ---------------------------------------------------------------------------
# 1. WebCode2M bbox -> class-grouped HTML
# ---------------------------------------------------------------------------
SKIP_TAGS = {"script", "style", "noscript", "link", "meta", "head", "title", "br", "hr", "svg", "path", "iframe"}
TEXT_TAGS = {"h1", "h2", "h3", "h4", "h5", "h6", "p", "a", "span", "li", "td", "th", "label", "button", "strong", "em", "b", "code"}
ALLOWED_BBOX_TAGS = TEXT_TAGS | {"div", "ul", "ol", "form", "input", "table", "tbody", "thead", "tr", "section", "nav", "header", "footer", "main", "button"}


def overlap_y(a, b):
    top = max(a[1], b[1])
    bot = min(a[1] + a[3], b[1] + b[3])
    h = min(a[3], b[3]) or 1
    return max(0, bot - top) / h > 0.6


def build_from_bbox(bb: dict):
    style_cls: dict[str, str] = {}
    fonts: collections.Counter = collections.Counter()
    bg_colors: collections.Counter = collections.Counter()

    def style_to_class(st: str) -> str:
        # pull font-family out into body default
        nonlocal fonts
        m = re.search(r"font-family:([^;]+)", st)
        if m:
            fonts[m.group(1)] += 1
            st = re.sub(r"font-family:[^;]+;?", "", st).strip(";")
            st = ";".join(x for x in st.split(";") if x)
        m2 = re.search(r"(?:background-color|background):([^;]+)", st)
        if m2 and ("#" in m2.group(1) or "rgb" in m2.group(1)):
            bg_colors[m2.group(1)] += 1
        if not st:
            return ""
        if st not in style_cls:
            style_cls[st] = f"s{len(style_cls) + 1}"
        return style_cls[st]

    used_flex = [False]

    def render(n, parent_color="", depth=0) -> str:
        if depth > 14:
            return ""
        tag = (n.get("type") or "div").lower()
        if tag in SKIP_TAGS:
            return ""
        if tag == "html":
            tag = "main"
        if tag not in ALLOWED_BBOX_TAGS:
            tag = "div"
        txt = re.sub(r"\s+", " ", (n.get("content") or "").strip())
        if len(txt) > 110:
            txt = txt[:107] + "..."

        raw_style = n.get("style") or ""
        if parent_color and f"color:{parent_color}" in raw_style.replace(" ", ""):
            # remove exact duplicate inherited color
            parts = [p for p in raw_style.split(";") if p.strip() and not p.strip().startswith("color:") or p.strip().startswith("background")]
            raw_style = ";".join(parts)
        st = clean_style(raw_style)
        cur_color = ""
        mc = re.search(r"(?:^|;)color:([^;]+)", st)
        if mc:
            cur_color = mc.group(1)

        kids = [c for c in (n.get("children") or []) if (c.get("type") or "").lower() not in SKIP_TAGS]
        kid_htmls = []
        for c in kids:
            ch = render(c, cur_color, depth + 1)
            if ch:
                kid_htmls.append(ch)

        # collapse unstyled single-child div wrappers
        if tag == "div" and not st and len(kid_htmls) == 1 and not txt:
            return kid_htmls[0]

        horiz = False
        if 2 <= len(kids) <= 8:
            with_bb = [c for c in kids if c.get("bbox")]
            if len(with_bb) >= 2:
                xs = [c["bbox"][0] for c in with_bb]
                if max(xs) - min(xs) > 140:
                    hcount = sum(
                        1 for i in range(len(with_bb) - 1)
                        if overlap_y(with_bb[i]["bbox"], with_bb[i + 1]["bbox"])
                    )
                    horiz = hcount >= (len(with_bb) - 1) * 0.6

        if tag in ("input",):
            cls = style_to_class(st)
            ph = htmlmod.escape(txt or "Search")
            cattr = f' class="{cls}"' if cls else ""
            return f'<input type="text" placeholder="{ph}"{cattr}>'

        inner_list = []
        if txt and (tag in TEXT_TAGS or not kid_htmls):
            inner_list.append(htmlmod.escape(txt))
        inner_list.extend(kid_htmls)
        if not inner_list and tag == "div":
            return ""

        cls_list = []
        if horiz:
            cls_list.append("r")
            used_flex[0] = True
        sc = style_to_class(st)
        if sc:
            cls_list.append(sc)
        cattr = f' class="{" ".join(cls_list)}"' if cls_list else ""
        inner = "".join(inner_list)
        if tag == "a":
            return f'<a href="#"{cattr}>{inner}</a>'
        return f"<{tag}{cattr}>{inner}</{tag}>"

    # unwrap outer body/main chains to meaningful top blocks
    top: list[dict] = []

    def collect_top(node):
        kids = node.get("children") or []
        st = node.get("style") or ""
        if len(kids) == 1 and not (node.get("content") or "").strip():
            collect_top(kids[0])
        else:
            for c in kids:
                top.append(c)
            if not kids and st:
                top.append(node)

    collect_top(bb)
    if not top:
        top = [bb]

    base_css_parts = [
        "*{box-sizing:border-box}",
        "body{margin:0;padding:16px;background:#fff;color:#222;font-family:{FONT}}",
        "a{text-decoration:none;color:inherit}",
        "ul,ol{list-style:none;padding:0;margin:0}",
        "img{max-width:100%}",
        "input{border:1px solid #ccc;border-radius:6px;padding:8px}",
    ]
    if used_flex[0]:
        pass

    blocks_html = []
    for t in top:
        h = render(t)
        if h:
            blocks_html.append(h)

    font = fonts.most_common(1)[0][0] if fonts else "system-ui,sans-serif"
    rules = []
    for st, cls in style_cls.items():
        rules.append(f".{cls}{{{st}}}")
    if used_flex[0]:
        rules.insert(0, ".r{display:flex;flex-wrap:wrap;gap:14px;align-items:center}")
    css_base = "\n".join(base_css_parts).replace("{FONT}", font)
    full_css = css_base + "\n" + "\n".join(rules)

    # greedily keep complete top-level blocks that fit completion budget
    chosen = []
    for bh in blocks_html[:6]:
        cand_body = "\n".join(chosen + [bh])
        cand_doc = serialize_doc(cand_body, full_css, title="")
        comp_ids = TOK(cand_doc, add_special_tokens=False)["input_ids"]
        if len(comp_ids) > MAX_COMP_TOK and chosen:
            break
        chosen.append(bh)

    body_out = "\n".join(chosen)
    if len(body_out.strip()) < 120 or "<" not in body_out:
        return "", {}
    soup = BeautifulSoup(body_out, "html.parser")
    title_m = ""
    for htag in ("h1", "h2"):
        el = soup.find(htag)
        if el and el.get_text(strip=True):
            title_m = el.get_text(" ", strip=True)
            break
    css_out = full_css
    doc = serialize_doc(body_out, css_out, title=title_m or "Web page")

    meta = {
        "title": title_m,
        "h1": title_m,
        "font": font,
        "bg": bg_colors.most_common(1)[0][0] if bg_colors else "",
        "links": [a.get_text(" ", strip=True) for a in soup.find_all("a") if a.get_text(strip=True)][:5],
        "has_form": bool(soup.find("form") or soup.find("input")),
        "has_table": bool(soup.find("table")),
        "blocks": len(chosen),
    }
    return doc, meta


# ---------------------------------------------------------------------------
# 2. Human template sources (HTML5 UP, StartBootstrap) + WebUI
# ---------------------------------------------------------------------------
def page_prompts(meta: dict, rng: random.Random) -> str:
    title = meta.get("title") or meta.get("h1") or "Səhifə"
    topic_en = title if title != "Səhifə" else "a modern website"
    links = [l for l in meta.get("links", []) if 1 < len(l) < 24][:4]
    nav_az = ("üst menyuda " + ", ".join(f'"{x}"' for x in links) + " keçidləri, ") if links else ""
    nav_en = (f"navigation links ({', '.join(links)}) and ") if links else ""
    bg = meta.get("bg") or ""
    font = (meta.get("font") or "").split(",")[0]
    extra_az = []
    if meta.get("has_form"):
        extra_az.append("giriş/axtarış formu")
    if meta.get("has_table"):
        extra_az.append("məlumat cədvəli")
    extra_str = (", həmçinin " + " və ".join(extra_az)) if extra_az else ""

    az_specific = [
        f'"{title}" üçün tam, self-contained HTML/CSS veb sənədi yaz. {nav_az}əlavə olaraq {meta.get("blocks", 3)} məzmun bloku olsun{extra_str}. Ümumi arxa plan rəngi {bg}, font isə {font} olsun. Bütün stillər <style> blokunda olsun.',
        f'Bir veb səhifə hazırla (tək HTML faylı, daxili CSS ilə, internetsiz də düzgün görünsün). Sənəd "{title}" mövzusuna aid olsun; {nav_az}vurğulanan rənglərdən {bg} istifadə olun.',
        f'Təmiz və səliqəli HTML+CSS ilə aşağıdakı səhifəni qur: başlıq "{title}", {nav_en}arxaplanda {bg}. Kodu yalnız tam HTML sənədi şəklində ver.',
    ]
    az_generic = [
        "Mənim üçün peşəkar görünüşlü, müasir bir veb səhifə hazırla. Tam HTML sənədi ver, bütün CSS daxilində olsun ki, brauzerdə birbaşa açıb işlədə bilim.",
        "Tam və işlək bir HTML/CSS veb sənədi yaz. Dizaynı səliqəli, kartlar və menyusu olan, internetsiz də normal görünən bir səhifə olsun.",
        "Sənə bir veb sənəd lazımdır: tək fayl, xarici kitabxana olmadan işləyən, gözəl rəng seçimli tam HTML+CSS kodu yaz.",
        "Veb saytımın ana səhifəsini yığıb ver. Təmiz HTML5 və CSS istifadə et, bütün kodu bir sənəddə topla.",
    ]
    en_specific = [
        f'Build a complete single-file HTML page titled "{title}" with embedded CSS. Include {nav_en}{meta.get("blocks", 3)} well-spaced content sections. Palette around {bg}, font {font}. Everything must render offline.',
        f'Write a complete, valid HTML5 document with an internal <style> block for a webpage about "{title}". It should have {nav_en}a clean responsive layout and render without any external assets.',
    ]
    en_generic = [
        "Create a polished, complete single-file HTML webpage with embedded CSS. No external dependencies; it must look clean when opened directly in a browser.",
        "Write a complete self-contained HTML and CSS landing page. Return only the full HTML document.",
        "Generate a clean, modern, multi-section HTML page with inline <style> CSS. Output only the complete HTML code.",
    ]
    r = rng.random()
    if r < 0.26:
        return rng.choice(az_generic)
    if r < 0.50:
        return rng.choice(az_specific)
    if r < 0.75:
        return rng.choice(en_specific)
    return rng.choice(en_generic)


def component_prompts(kind: str, rng: random.Random) -> str:
    az_map = {
        "hero": "Sayt üçün gözəl, müasir hero (giriş) bölməsi yaz: böyük başlıq, qısa təsvir və hərəkətə keçid düyməsi olsun. Tam HTML sənədi içində, daxili CSS ilə ver.",
        "nav": "Veb səhifə üçün təmiz, responsive üst navigasiya paneli və ana səhifə giriş bloku hazırla. Bütün CSS sənədin içində olsun.",
        "features": "Xüsusiyyətlər (features) bölməsi olan tam HTML sənədi yaz: səliqəli kartlar, ikonlar və müasir rənglərlə. Xarici CSS lazım olmasın.",
        "form": "Zövqlü və funksional əlaqə/qeydiyyat forması olan tam HTML/CSS sənədi yaz. Stillər daxilində, tək fayl kimi olsun.",
        "footer": "Tam HTML sənədi içində zövqlü footer və alt məlumat bölməsi hazırla, bütün stillər <style> daxilində olsun.",
        "page": "Aşağıdakı üslubda tam, self-contained HTML səhifə hazırla. Bütün CSS sənədin <style> blokunda olsun və internetsiz açılsın.",
    }
    en_map = {
        "hero": "Build a clean, modern hero section with a strong headline, supporting text and call-to-action button. Return a complete standalone HTML document with embedded CSS.",
        "nav": "Create a polished navigation bar and landing hero in a single self-contained HTML file with embedded CSS.",
        "features": "Write a features/pricing card section in clean HTML and CSS. Return a complete single-file HTML document, no external stylesheets.",
        "form": "Build a well-styled contact/sign-up form section with clean typography and spacing. Return a complete standalone HTML file with embedded CSS.",
        "footer": "Create a clean multi-column footer layout with links and brand text in a complete single-file HTML document with embedded CSS.",
        "page": "Create a complete, self-contained HTML webpage in this style. Use only embedded <style> CSS so it renders offline without external dependencies.",
    }
    pool_az, pool_en = az_map[kind], en_map[kind]
    return pool_az if rng.random() < 0.5 else pool_en


def extract_template_units(raw_html: str, css_text: str, attribution: str, rng: random.Random):
    soup = BeautifulSoup(raw_html, "html.parser")
    title = (soup.title.string.strip() if soup.title and soup.title.string else "").strip()
    inline_styles = "\n".join(s.get_text() for s in soup.find_all("style"))
    clean_soup_dom(soup)
    body = soup.body or soup

    # gather candidate containers + fragment units
    units = []
    full_inner = body.decode_contents()
    units.append(("page", full_inner, title))

    wrapper = soup.find(id="wrapper") or body
    blocks = wrapper.find_all(["section", "header", "footer", "nav"], recursive=False)
    if len(blocks) < 2:
        blocks = [b for b in body.find_all(["section", "header", "footer", "nav"], recursive=False)]
    for idx, b in enumerate(blocks):
        kind = "page"
        cls_str = " ".join(b.get("class") or []).lower()
        bname = (b.get("id") or "").lower() + " " + cls_str
        if b.name in ("header", "nav") or "nav" in bname:
            kind = "nav" if idx == 0 else "nav"
        elif b.name == "footer":
            kind = "footer"
        elif b.find("form") and b.find("input"):
            kind = "form"
        elif b.find(["h1"]) or idx == 0:
            kind = "hero"
        elif b.find_all(["article", "section", "div"], limit=12):
            txt_tags = len(b.find_all(["h2", "h3"]))
            kind = "features" if txt_tags >= 2 else "page"
        units.append((kind, str(b), b.get("id") or title))

    results = []
    seen_frag = set()
    for kind, frag_html, label in units:
        if len(frag_html) < 200:
            continue
        fsoup = BeautifulSoup(frag_html, "html.parser")
        classes, ids = html_classes_ids(fsoup)
        # keep base tag selectors too by checking base tags exist
        sub_css = subset_css(css_text + "\n" + inline_styles, classes, ids, max_chars=7500 if kind == "page" else 5500)
        base_css = "body{margin:0;font-family:system-ui,-apple-system,Segoe UI,sans-serif;line-height:1.5}*{box-sizing:border-box}img{max-width:100%}"
        doc = serialize_doc(frag_html, base_css + "\n" + sub_css, title=(label if kind == "page" else f"{title or 'Web'} - {kind}"))
        # sanity parse
        psoup = BeautifulSoup(doc, "html.parser")
        norm = re.sub(r"\s+", " ", psoup.body.decode_contents() if psoup.body else doc)[:400]
        if norm in seen_frag:
            continue
        seen_frag.add(norm)
        results.append((kind, doc))
    return results


def download_html5up(limit_templates: int = 14):
    req = urllib.request.Request("https://html5up.net/", headers={"User-Agent": "Mozilla/5.0"})
    html_txt = urllib.request.urlopen(req, timeout=30).read().decode("utf-8", errors="replace")
    names = []
    for m in re.finditer(r'href="/([a-z0-9-]+)/download"', html_txt):
        if m.group(1) not in names:
            names.append(m.group(1))
    print("HTML5 UP templates found:", len(names), names[:limit_templates], flush=True)
    out_dirs = []
    for name in names[:limit_templates]:
        d = RAW_DIR / "html5up" / name
        if (d / "index.html").exists():
            out_dirs.append(d)
            continue
        url = f"https://html5up.net/{name}/download"
        try:
            r = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
            data = urllib.request.urlopen(r, timeout=60).read()
            zf = zipfile.ZipFile(io.BytesIO(data))
            d.mkdir(parents=True, exist_ok=True)
            for member in zf.namelist():
                norm = member.lstrip("./")
                if norm.startswith("assets/css/") and norm.endswith(".css"):
                    dest = d / norm
                    dest.parent.mkdir(parents=True, exist_ok=True)
                    dest.write_bytes(zf.read(member))
                elif norm.endswith(".html") and "/" not in norm:
                    (d / norm).write_bytes(zf.read(member))
            out_dirs.append(d)
            print(f"  html5up {name} OK ({len(data)//1024} KB zip)", flush=True)
        except Exception as e:
            print(f"  html5up {name} ERR {type(e).__name__}: {e}", flush=True)
    return out_dirs


def download_startbootstrap():
    repos = [
        "startbootstrap-modern-business",
        "startbootstrap-business-frontpage",
        "startbootstrap-landing-page",
        "startbootstrap-agency",
        "startbootstrap-creative",
        "startbootstrap-freelancer",
        "startbootstrap-stylish-portfolio",
        "startbootstrap-one-page-wonder",
    ]
    base_dir = RAW_DIR / "startbootstrap"
    base_dir.mkdir(parents=True, exist_ok=True)
    for repo in repos:
        d = base_dir / repo
        marker = d / "done.flag"
        if marker.exists():
            continue
        try:
            info = json.loads(urllib.request.urlopen(f"https://api.github.com/repos/StartBootstrap/{repo}", timeout=30).read())
            branch = info.get("default_branch", "master")
            tree_url = f"https://api.github.com/repos/StartBootstrap/{repo}/git/trees/{branch}?recursive=1"
            tree = json.loads(urllib.request.urlopen(tree_url, timeout=30).read())
            wanted = []
            for item in tree.get("tree", []):
                p = item["path"]
                if re.match(r"^dist/[^/]+\.html$", p) or p == "dist/css/styles.css" or re.match(r"^dist/assets/.*\.css$", p):
                    wanted.append(p)
            if "dist/css/styles.css" not in wanted:
                # fallback any css directly under dist/css
                csses = [i["path"] for i in tree.get("tree", []) if i["path"].startswith("dist/css/") and i["path"].endswith(".css")]
                wanted.extend(csses[:2])
            for p in wanted:
                raw_url = f"https://raw.githubusercontent.com/StartBootstrap/{repo}/{branch}/{p}"
                raw = urllib.request.urlopen(raw_url, timeout=60).read()
                dest = d / p
                dest.parent.mkdir(parents=True, exist_ok=True)
                dest.write_bytes(raw)
            (d / "branch.txt").write_text(branch)
            marker.write_text("ok")
            print(f"  startbootstrap {repo} OK ({len(wanted)} files)", flush=True)
        except Exception as e:
            print(f"  startbootstrap {repo} ERR {type(e).__name__}: {e}", flush=True)
    return base_dir


def load_css_for_dir(d: Path) -> str:
    parts = []
    for cssp in sorted(d.rglob("*.css")):
        if "fontawesome" in cssp.name.lower() or "bootstrap-icons" in cssp.name.lower():
            continue
        try:
            parts.append(cssp.read_text(encoding="utf-8", errors="ignore"))
        except Exception:
            pass
    return "\n".join(parts)


def msg_obj(prompt: str, code: str, use_sys: bool, lang_az: bool, rng: random.Random):
    msgs = []
    if use_sys:
        msgs.append({"role": "system", "content": SYS_AZ if lang_az else SYS_EN})
    msgs.append({"role": "user", "content": prompt})
    msgs.append({"role": "assistant", "content": code})
    return {"messages": msgs}


def fits_budget(row: dict) -> tuple[bool, int]:
    msgs = row["messages"]
    p_text = TOK.apply_chat_template(msgs[:-1], tokenize=False, add_generation_prompt=True)
    f_text = TOK.apply_chat_template(msgs, tokenize=False, add_generation_prompt=False)
    f_ids = TOK(f_text, add_special_tokens=False)["input_ids"]
    p_ids = TOK(p_text, add_special_tokens=False)["input_ids"]
    comp = len(f_ids) - len(p_ids)
    if len(f_ids) > MAX_FULL_TOK or comp < MIN_COMP_TOK or comp > MAX_COMP_TOK:
        return False, comp
    # also ensure common prefix alignment works (p_ids prefix of f_ids)
    pref = 0
    for a, b in zip(p_ids, f_ids):
        if a != b:
            break
        pref += 1
    if pref >= len(f_ids) - 4 or len(f_ids) - pref > MAX_COMP_TOK + 30:
        return False, comp
    return True, comp


def main():
    rng = random.Random(42)
    all_rows: list[dict] = []
    hashes: set[str] = set()
    stats: collections.Counter = collections.Counter()

    def add_candidate(messages, code, source, lang_az):
        norm = re.sub(r"\s+", "", code)
        if len(norm) < 400:
            stats[f"{source}_tiny"] += 1
            return False
        h = hashlib.md5(norm.encode("utf-8", errors="ignore")).hexdigest()
        if h in hashes:
            stats[f"{source}_dup"] += 1
            return False
        row = {"messages": messages, "source": source}
        ok, comp = fits_budget(row)
        if not ok:
            stats[f"{source}_len_rej"] += 1
            return False
        hashes.add(h)
        all_rows.append({"messages": messages, "source": source, "_comp": comp})
        stats[source] += 1
        return True

    # ---- Source 1: WebCode2M purified ----
    print("=== Source 1: WebCode2M purified (CC-BY-4.0) ===", flush=True)
    wc_shards = [
        "data/00002.parquet", "data/00011.parquet", "data/00037.parquet", "data/00083.parquet",
        "data/00139.parquet", "data/00221.parquet", "data/00317.parquet", "data/00451.parquet",
        "data/00603.parquet", "data/00789.parquet", "data/01011.parquet", "data/01277.parquet",
    ]
    target_wc = 1350
    for sh in wc_shards:
        if stats["webcode2m"] >= target_wc:
            break
        n_before = stats["webcode2m"]
        scanned = 0
        try:
            for r in read_hf_batches("xcodemind/webcode2m_purified", sh, ["bbox", "text", "lang", "score", "hash"], max_rows=340, batch_size=80):
                if stats["webcode2m"] >= target_wc:
                    break
                scanned += 1
                if r.get("lang") != "en" or r.get("score", 0) < 3:
                    continue
                try:
                    bb = json.loads(r["bbox"]) if isinstance(r["bbox"], str) else r["bbox"]
                    doc, meta = build_from_bbox(bb)
                    if not meta or not doc:
                        continue
                except Exception:
                    continue
                if len(doc) < 900 or len(doc) > 4600:
                    continue
                prompt = page_prompts(meta, rng)
                lang_az = "ə" in prompt or any(w in prompt.lower() for w in ["sənədi", "səhifə", "hazırla", "təmiz", "rəng", "bölmə", "üst", "daxil"])
                use_sys = rng.random() < 0.35
                m = msg_obj(prompt, doc, use_sys, lang_az, rng)["messages"]
                add_candidate(m, doc, "webcode2m", lang_az)
        except Exception as e:
            print(f"  shard {sh} error {type(e).__name__}: {e}", flush=True)
        print(f"  {sh}: scanned={scanned}, wc added={stats['webcode2m'] - n_before} (total {stats['webcode2m']})", flush=True)

    # ---- Source 2: ronantakizawa/webui (MIT) ----
    print("=== Source 2: WebUI (MIT) ===", flush=True)
    seen_ids = set()
    target_webui = 550
    for sh in ["data/train-00000-of-00012.parquet", "data/train-00003-of-00012.parquet", "data/train-00007-of-00012.parquet"]:
        if stats["webui"] >= target_webui:
            break
        cols = ["sample_id", "html", "css", "viewport", "source_name", "css_framework", "description"]
        for r in read_hf_batches("ronantakizawa/webui", sh, cols, max_rows=2451, batch_size=100):
            if stats["webui"] >= target_webui:
                break
            if r.get("viewport") != "desktop" or r.get("css_framework") != "vanilla":
                continue
            sid = r.get("sample_id")
            if sid in seen_ids:
                continue
            seen_ids.add(sid)
            raw_html = r.get("html") or ""
            extra_css = r.get("css") or ""
            desc = (r.get("description") or "").strip()
            if len(raw_html) < 700 or len(raw_html) > 32000 or len(desc) < 50:
                continue
            try:
                soup = BeautifulSoup(raw_html, "html.parser")
                title = soup.title.string.strip() if soup.title and soup.title.string else ""
                inline_css = "\n".join(s.get_text() for s in soup.find_all("style"))
                clean_soup_dom(soup)
                body = soup.body or soup
                inner = body.decode_contents()
                # if inner is too large, keep leading complete sections inside main container
                inner_len = len(inner)
                if inner_len > 5200:
                    top_blocks = body.find_all(["header", "nav", "section", "main", "footer", "div"], recursive=False)
                    kept = []
                    tot = 0
                    for tb in top_blocks:
                        if tb.name == "div" and not tb.find(["h1", "h2", "nav"]):
                            continue
                        s = str(tb)
                        if tot + len(s) > 5200 and kept:
                            break
                        kept.append(s)
                        tot += len(s)
                    if kept:
                        inner = "\n".join(kept)
                fsoup = BeautifulSoup(inner, "html.parser")
                classes, ids = html_classes_ids(fsoup)
                sub_css = subset_css(inline_css + "\n" + extra_css, classes, ids, max_chars=7000)
                base_css = "body{margin:0;font-family:system-ui,sans-serif;line-height:1.5}*{box-sizing:border-box}img{max-width:100%}a{color:inherit}"
                doc = serialize_doc(inner, base_css + "\n" + sub_css, title=title[:60] or "Web page")
                if len(doc) > 6200:
                    continue
                desc_clean = re.sub(r"^(Desktop|Mobile|Tablet) view:\s*", "", desc).strip()
                desc_clean = desc_clean[:380]
                if rng.random() < 0.5:
                    prompt = f"Aşağıdakı dizayn təsvirinə uyğun, tam və tək faylda işləyən HTML/CSS sənədi yaz. Bütün CSS <style> blokunda olsun, xarici fayla ehtiyac olmasın. Yalnız HTML kodunu qaytar.\n\nTəsvir: {desc_clean}"
                    lang_az = True
                else:
                    prompt = f"Create a complete single-file HTML and CSS implementation matching this design brief. Keep all CSS inside an embedded <style> block and return only the HTML document.\n\nDesign brief: {desc_clean}"
                    lang_az = False
                use_sys = rng.random() < 0.3
                m = msg_obj(prompt, doc, use_sys, lang_az, rng)["messages"]
                add_candidate(m, doc, "webui", lang_az)
            except Exception:
                continue
        print(f"  webui after {sh}: {stats['webui']}", flush=True)

    # ---- Source 3: HTML5 UP (CC BY 3.0) ----
    print("=== Source 3: HTML5 UP (CC BY 3.0) ===", flush=True)
    up_dirs = download_html5up(limit_templates=16)
    for d in up_dirs:
        css_text = load_css_for_dir(d)
        if not css_text:
            continue
        for hp in sorted(d.glob("*.html")):
            try:
                raw = hp.read_text(encoding="utf-8", errors="ignore")
            except Exception:
                continue
            units = extract_template_units(raw, css_text, "HTML5 UP", rng)
            for kind, doc in units:
                if "<body>\n\n</body>" in doc or len(doc) < 1200:
                    continue
                kind_used = kind
                if kind_used not in ("hero", "nav", "features", "form", "footer", "page"):
                    kind_used = "page"
                # verify class tag consistency loosely
                prompt = component_prompts(kind_used, rng)
                lang_az = ("ə" in prompt or "bölmə" in prompt or "sənəd" in prompt)
                use_sys = rng.random() < 0.35
                m = msg_obj(prompt, doc, use_sys, lang_az, rng)["messages"]
                add_candidate(m, doc, "html5up", lang_az)
    print(f"  html5up total: {stats['html5up']}", flush=True)

    # ---- Source 4: StartBootstrap (MIT) ----
    print("=== Source 4: StartBootstrap (MIT) ===", flush=True)
    sb_base = download_startbootstrap()
    for repo_dir in sorted(sb_base.iterdir()):
        if not repo_dir.is_dir():
            continue
        css_text = load_css_for_dir(repo_dir)
        if not css_text:
            continue
        for hp in sorted(repo_dir.rglob("*.html")):
            try:
                raw = hp.read_text(encoding="utf-8", errors="ignore")
            except Exception:
                continue
            units = extract_template_units(raw, css_text, "StartBootstrap", rng)
            for kind, doc in units:
                prompt = component_prompts(kind if kind in ("hero", "nav", "features", "form", "footer", "page") else "page", rng)
                lang_az = ("ə" in prompt or "bölmə" in prompt or "sənəd" in prompt)
                use_sys = rng.random() < 0.35
                m = msg_obj(prompt, doc, use_sys, lang_az, rng)["messages"]
                add_candidate(m, doc, "startbootstrap", lang_az)
    print(f"  startbootstrap total: {stats['startbootstrap']}", flush=True)

    # ---- Replay from phase 1 (identity + Azerbaijani) ----
    print("=== Replay: identity + AZ ===", flush=True)
    az_rows = []
    with open(ROOT / "data" / "fastel_az_sft.jsonl", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line:
                az_rows.append(json.loads(line))
    id_rows = []
    gen_rows = []
    for r in az_rows:
        msgs = r.get("messages", [])
        txt_all = " ".join(m.get("content", "") for m in msgs)
        is_id = ("Fastel" in txt_all and any(k in txt_all.lower() for k in ["kim", "who", "hazırla", "created", "developed", "model", "chatgpt", "qwen", "gemma", "openai", "fastel llm"])) or any(
            "fastel" in m.get("content", "").lower() and m.get("role") == "assistant" and len(m.get("content", "")) < 600 for m in msgs
        )
        (id_rows if is_id else gen_rows).append(r)
    replay_id = id_rows[:260]
    replay_gen = rng.sample(gen_rows, min(140, len(gen_rows)))
    replay = replay_id + replay_gen
    rng.shuffle(replay)
    for r in replay:
        out = {"messages": r["messages"], "source": "replay_identity_az", "_comp": 200}
        all_rows.append(out)
    stats["replay_identity_az"] = len(replay)

    rng.shuffle(all_rows)
    for r in all_rows:
        r.pop("_comp", None)

    OUT_JSONL.parent.mkdir(parents=True, exist_ok=True)
    with open(OUT_JSONL, "w", encoding="utf-8", newline="\n") as f:
        for r in all_rows:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")

    eval_prompts = [
        {"lang": "az", "prompt": "Mənə şəxsi portfolio saytı üçün tam, tək faylda işləyən HTML/CSS sənədi hazırla. Koyu rəngli müasir dizayn, haqqımda, layihələr və əlaqə bölmələri olsun."},
        {"lang": "az", "prompt": "Kofe dükanı üçün isti rəngli, zövqlü landing page yaz. Tam HTML və daxili CSS olsun, xarici fayla ehtiyac olmasın."},
        {"lang": "az", "prompt": "Bir texnologiya startapı üçün müasir ana səhifə hazırla: yuxarıda menyu, ortada böyük başlıq və düymələr, aşağıda 3 xüsusiyyət kartı. Tək HTML faylı ver."},
        {"lang": "az", "prompt": "Zövqlü qeydiyyat (sign up) səhifəsi yaz: forma, giriş düyməsi və yan paneli olsun. Tam HTML+CSS kodu ver."},
        {"lang": "az", "prompt": "Restoran menyusu üçün HTML səhifəsi hazırla: kateqoriya keçidləri və qiymətləri ilə yemək kartları olsun. Sənəd internetsiz açılsın."},
        {"lang": "az", "prompt": "Sən Fastel LLM-sən. Mənim üçün minimalist blog ana səhifəsi yaz, açıq rəngli, serif başlıqlı, səliqəli HTML/CSS ilə."},
        {"lang": "en", "prompt": "Create a sleek dark-mode SaaS landing page as a single self-contained HTML file with embedded CSS. Include navbar, hero, three feature cards, pricing tiers and footer."},
        {"lang": "en", "prompt": "Build a photography portfolio webpage with a clean editorial layout. Return only a complete HTML document with embedded CSS that renders offline."},
        {"lang": "en", "prompt": "Write a complete HTML and CSS page for a fitness gym with a bold hero banner, class schedule table and membership cards."},
        {"lang": "en", "prompt": "Create a modern admin dashboard layout in pure HTML and CSS: left sidebar, top bar and four stat cards. Single file, embedded styles only."},
        {"lang": "en", "prompt": "Build a cozy bakery website landing page with warm cream and brown tones, a menu grid and an about section. Complete single-file HTML."},
        {"lang": "tr", "prompt": "Modern bir mimarlık stüdyosu için tek dosyalık, dahili CSS kullanan tam bir HTML ana sayfası yaz."},
    ]
    EVAL_JSON.write_text(json.dumps(eval_prompts, ensure_ascii=False, indent=2), encoding="utf-8")

    print("=== SUMMARY ===", flush=True)
    for k, v in stats.most_common():
        print(f"  {k}: {v}", flush=True)
    print(f"Wrote {len(all_rows)} rows -> {OUT_JSONL}", flush=True)


if __name__ == "__main__":
    main()
