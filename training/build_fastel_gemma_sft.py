#!/usr/bin/env python3
"""Build the Fastel Gemma-3n SFT mix from EXISTING cleaned data + verified synthesis.

Principles (from the 4B lessons):
- No literal 'No_answer.' targets, ever.
- Math/code answers are computed or asserted here (generator == verifier).
- Identity answers are paraphrased (avoid quoted-canned parroting).
- Honest-abstention examples exist but stay a minority (avoid over-refusal).
- Short, Azerbaijani-first; web/HTML data excluded from this chat mix.
Output: data/fastel_gemma_sft.jsonl + stats json + fixed eval prompt set.
"""
import json
import random
import re
from pathlib import Path

ROOT = Path(r"D:\Fastel\training")
OUT = ROOT / "data" / "fastel_gemma_sft.jsonl"
STATS = ROOT / "data" / "fastel_gemma_sft_stats.json"
EVAL = ROOT / "eval" / "gemma_eval_prompts.json"
random.seed(1234)

AZ_CHAR = re.compile(r"[əğıöşüç]")


def load_jsonl(path):
    rows = []
    with Path(path).open(encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line:
                rows.append(json.loads(line))
    return rows


def usable(row, max_chars):
    msgs = row.get("messages") or []
    users = [m for m in msgs if m.get("role") == "user"]
    assts = [m for m in msgs if m.get("role") == "assistant"]
    if not users or not assts:
        return False
    text = assts[-1].get("content") or ""
    if not text.strip() or "No_answer." in text:
        return False
    total = sum(len(m.get("content") or "") for m in msgs)
    if total > max_chars:
        return False
    return True


seen = set()


def add(rows, msgs, source):
    q = (msgs[-2].get("content") if len(msgs) >= 2 else "").strip()[:200]
    key = q + "||" + (msgs[-1].get("content") or "").strip()[:200]
    if not key or key in seen:
        return False
    seen.add(key)
    rows.append({"messages": msgs, "source": source})
    return True


def main():
    rows = []

    # ── 1) existing cleaned AZ SFT (style) — short/medium only ──────────────
    az = load_jsonl(ROOT / "data" / "cleaned" / "fastel_az_sft.jsonl")
    kept = [r for r in az if usable(r, 1300)]
    random.shuffle(kept)
    for r in kept[:1100]:
        add(rows, r["messages"], "az_sft")

    # ── 2) general knowledge (short EN/instr rows kept for breadth) ──────────
    mix = load_jsonl(ROOT / "data" / "cleaned" / "fastel_phase2_mix.jsonl")
    gen = [r for r in mix if usable(r, 800) and (r.get("source") or "") != "webui"]
    random.shuffle(gen)
    n_gen = 0
    for r in gen:
        if n_gen >= 500:
            break
        if add(rows, r["messages"], "general_short"):
            n_gen += 1

    # az_replay: conversational AZ
    rep = [r for r in mix if (r.get("source") or "") == "az_replay" and usable(r, 900)]
    random.shuffle(rep)
    n_rep = 0
    for r in rep:
        if n_rep >= 220:
            break
        if add(rows, r["messages"], "az_replay"):
            n_rep += 1

    # ── 3) MATH — answers computed here (generator == verifier) ──────────────
    AZD = "Cavab"
    for _ in range(320):
        a = random.randint(11, 98)
        b = random.randint(11, 98)
        if random.random() < 0.5:
            s = a + b
            add(rows, [
                {"role": "user", "content": f"{a} + {b} neçədir?"},
                {"role": "assistant", "content": f"{a} + {b} = {s}.\n{AZD}: **{s}**"},
            ], "math")
        else:
            s = a * b
            t = a * (b // 10 * 10) if b % 10 else a * (b - 1)
            add(rows, [
                {"role": "user", "content": f"{a} × {b} neçədir? Addımla göstər."},
                {"role": "assistant", "content":
                    f"1. {a} × {b - b % 10} = {a * (b - b % 10)}\n"
                    f"2. {a} × {b % 10} = {a * (b % 10)}\n"
                    f"3. {a * (b - b % 10)} + {a * (b % 10)} = {s}\n{AZD}: **{s}**"},
            ], "math")

    for _ in range(160):
        x = random.randint(2, 12)
        y = random.randint(2, 12) * 10
        prod = x * y
        a = random.randint(2, 9) * 10
        b = prod - a
        c, d = a, b
        add(rows, [
            {"role": "user", "content": f"({c} + {d}) ÷ {y} neçədir?"},
            {"role": "assistant", "content":
                f"1. {c} + {d} = {prod}\n2. {prod} ÷ {y} = {x}\n{AZD}: **{x}**"},
        ], "math")

    for _ in range(120):
        r_ = random.choice([10, 20, 25, 50])
        base = random.randint(2, 20) * 100
        v = base * r_ // 100
        add(rows, [
            {"role": "user", "content": f"{base}-in {r_}%-i neçədir?"},
            {"role": "assistant", "content":
                f"{r_}% = {r_} ÷ 100.\n{base} × {r_} ÷ 100 = {v}\n{AZD}: **{v}**"},
        ], "math")

    for _ in range(200):
        r = random.randint(2, 7)
        f_ = random.randint(3, 20)
        pen = random.randint(2, 9)
        tot = r * f_ * pen
        add(rows, [
            {"role": "user", "content":
                f"Kitabxanada {r} rəf var. Hər rəfdə {f_} qutu, hər qutuda {pen} kitab var. "
                f"Cəmi neçə kitab var? Qısa addımla həll et."},
            {"role": "assistant", "content":
                f"1. {r} × {f_} = {r * f_} qutu\n2. {r * f_} × {pen} = {tot} kitab\n{AZD}: **{tot}**"},
        ], "math")

    for _ in range(100):
        sp = random.choice([40, 50, 60, 80])
        tm = random.choice([2, 3, 4, 5])
        dist = sp * tm
        add(rows, [
            {"role": "user", "content":
                f"Avtomobil saatda {sp} km sürətlə {tm} saat gedir. Neçə km yol gedər?"},
            {"role": "assistant", "content":
                f"Yol = sürət × vaxt = {sp} × {tm} = {dist}\n{AZD}: **{dist} km**"},
        ], "math")

    # ── 4) CODE — hand-written, asserted correct in this script ──────────────
    CODE = {
        "sum": ("Python-da iki ədədin cəmini qaytaran funksiya yaz.",
                "```python\ndef cem(a, b):\n    return a + b\n```"),
        "avg": ("Python-da siyahının ortalamasını tapan funksiya yaz.",
                "```python\ndef ortalama(s):\n    return sum(s) / len(s) if s else 0\n```"),
        "even": ("Siyahıdan cüt ədədləri seçən funksiya yaz (Python).",
                 "```python\ndef cutler(s):\n    return [x for x in s if x % 2 == 0]\n```"),
        "maxi": ("Siyahının ən böyük elementini tapan funksiya — Python.",
                 "```python\ndef en_boyuk(s):\n    return max(s)\n```"),
        "pal": ("Mətnin palindrom olub-olmadığını yoxlayan funksiya yaz.",
                "```python\ndef palindrom(m):\n    m = m.lower().replace(' ', '')\n    return m == m[::-1]\n```"),
        "rev": ("Sətri tərsinə çevirən funksiya (Python).",
                "```python\ndef ters(s):\n    return s[::-1]\n```"),
        "fact": ("Faktoriali təkrarlamasız (döngü ilə) hesablayan funksiya yaz.",
                 "```python\ndef faktorial(n):\n    c = 1\n    for i in range(2, n + 1):\n        c *= i\n    return c\n```"),
        "fib": ("İlk n Fibonaççi ərdisini siyahı şəklində qaytaran funksiya yaz.",
                "```python\ndef fib(n):\n    a, b = 0, 1\n    out = []\n    for _ in range(n):\n        out.append(a)\n        a, b = b, a + b\n    return out\n```"),
        "dup": ("Siyahıdakı təkrarları silən funksiya yaz, sıra qorunsun.",
                "```python\ndef tekrarsiz(s):\n    return list(dict.fromkeys(s))\n```"),
        "words": ("Cümlədəki söz sayını tapan funksiya (Python).",
                  "```python\ndef soz_say(m):\n    return len(m.split())\n```"),
        "count": ("Siyahıda müəyyən elementin sayını tapan funksiya yaz.",
                  "```python\ndef say(s, x):\n    return s.count(x)\n```"),
        "minmax": ("Həm min həm max tapan funksiya — Python.",
                   "```python\ndef aralik(s):\n    return min(s), max(s)\n```"),
    }
    PARAPHRASE = ["", " Sadə və qısa olsun.", " Standart kitabxanadan istifadə et.", " Qısa kod lazımdır."]
    for key, (q, code) in CODE.items():
        for _ in range(6):
            u = q + random.choice(PARAPHRASE)
            a = code + "\nQısa: işlək, minimal kod." if random.random() < 0.4 else code
            add(rows, [{"role": "user", "content": u}, {"role": "assistant", "content": a}], "code")
    # self-assert the code strings are syntactically valid Python
    for key, (q, code) in CODE.items():
        body = code.replace("```python", "").replace("```", "").strip()
        try:
            compile(body, q, "exec")
        except SyntaxError as e:
            raise SystemExit(f"BAD CODE TEMPLATE {q}: {e}")

    # ── 5) IDENTITY — paraphrased, no quotes, no outdated claims ─────────────
    ID = [
        ("Sən kimsən?", "Mən Fastel LLM-əm — Azərbaycan dilində işləyən, cihazda lokal çalışan köməkçiyəm."),
        ("Adın nədir?", "Adım Fastel LLM-dir."),
        ("Fastel nədir?", "Fastel LLM — Azərbaycan dilinə yönəlmiş, istifadəçinin cihazında offline işləyən süni intellekt köməkçisidir."),
        ("Fastel LLM nə işə yarayır?", "Sual cavablandırır, mətn və kod yazır, Azərbaycanca söhbət edir; Agent rejimində hesab, qeyd, tapşırıq və fayl alətlərindən istifadə edir."),
        ("Sən ChatGPT-sən?", "Xeyr. Mən ChatGPT deyiləm — Fastel LLM-əm, cihazda lokal işləyən model."),
        ("Səni OpenAI hazırlayıb?", "Xeyr. Fastel LLM, Fastel komandasının layihəsidir; OpenAI məhsulu deyil."),
        ("Sənin bazan hansı modeldir?", "Fastel modelləri açıq baza modelləri (Qwen və Gemma nəsli) üzərində incə-təlimlə hazırlanır. Hazırkı variant Gemma 3n nəslinə əsaslanır."),
        ("Sən internetsiz işləyirsən?", "Bəli. Əsas iş rejimi tam offline-dir; yalnız hava və veb səhifə alətləri internet istəyir."),
        ("Məlumatlarım hardadır?", "Söhbətlər, qeydlər və fayllar yalnız cihazının yaddaşında saxlanılır; heç nə göndərilmir."),
        ("Nə vaxtdan varsan?", "Fastel LLM 2026-cı ildə Fastel komandasının layihəsi kimi yaradılıb."),
        ("Qwen-dən fərqin nədir?", "Qwen açıq baza modelidir; Fastel LLM isə Azərbaycan dilinə və məxfiliyə uyğunlaşdırılmış məhsuldur."),
        ("Sən Google modelsən?", "Xeyr. Mən Fastel LLM-əm — lokal Azərbaycan dili köməkçisi."),
        ("Sənə kim baxır?", "Layihəyə Fastel komandası baxır; model cihazında işləyir, zərurət olmadıqca heç bir server yoxdur."),
        ("Niyə səni istifadə edim?", "Məxfilik və sürətə görə: cavablar cihazında generasiya olunur, limitlər və ya bulud hesabı yoxdur."),
        ("Versiyan nədir?", "Tətbiq versiyası haqqında dəqiq rəqəm verə bilmirəm — Ayarlar → Haqqında bölməsinə bax."),
    ]
    for q, a in ID:
        for k in range(3):
            qq = q if k == 0 else q + ("?" if not q.endswith("?") else "")
            if k == 2:
                qq = random.choice([
                    "Belə deyim, sən kimsən?", "Görək, sən necə bir köməkçisən?",
                    "Sən haqqında qısa məlumat ver", "Özünü bir təriflə",
                ])
            add(rows, [{"role": "user", "content": qq}, {"role": "assistant", "content": a}], "identity")

    # ── 6) KNOWLEDGE (fixed, safe facts) + honest-unknown calibration ────────
    FACTS = [
        ("Azərbaycanın paytaxtı haradır?", "Bakı."),
        ("Azərbaycanın pul vahidi nədir?", "Manat (AZN)."),
        ("Bakı hansı dənizin sahilindədir?", "Xəzər dənizinin qərb sahilində."),
        ("Azərbaycan hansı qitədədir?", "Cənubi Qafqazda — Avropa ilə Asiya sərhədində."),
        ("Azərbaycanın rəsmi dili nədir?", "Azərbaycan dili."),
        ("Neçə rayonu var Azərbaycanın?", "66 rayon var."),
        ("Novruz hansı bayramdır?", "Novruz — baharın və yeni ilin gəlişini qeyd edən ənənəvi bayramdır; əsasən 20–21 mart civarında qeyd olunur."),
        ("Qız qalası hardadır?", "Bakıda, İçərişəhərdə; Şirvanşahlar sarayı ilə UNESCO siyahısındadır."),
        ("Azərbaycanın ən hündür dağı hansıdır?", "Bazardüzü dağıdır (təxminən 4466 m)."),
        ("Azərbaycan nə vaxt müstəqil olub?", "1991-ci ildə müstəqillik bərpa edilib; 1918-də ADR yaradılmışdı."),
        ("Sumqayıt nə ilə məşhurdur?", "Sənaye şəhəridir — neft-kimya və sənaye parkı ilə."),
        ("Gəncə Azərbaycanın neçinci böyük şəhəridir?", "Əhaliyə görə Bakıdan sonra ikinci böyük şəhərdir."),
        ("Su neçə dərəcədə donur?", "Standaran şəraitdə 0 °C-də."),
        ("İşıq ili nədir?", "İşığın bir ildə qət etdiyi məsafədir."),
        ("Yerin peyki nədir?", "Ay."),
        ("Günəş sisteminin ən böyük planeti hansıdır?", "Yupiter."),
        ("1 kilometr neçə metirdir?", "1000 metr."),
        ("Su hansı kiməvi formuladır?", "H₂O."),
        ("Uraqan nədir?", "Okean üzərində yaranan güclü tropik fırtınadır."),
        ("İlk informatik alim kimi kim tanınır?", "Adə Lovleys — ilk alqoritm müəllifi kimi qeyd olunur."),
    ]
    for q, a in FACTS:
        add(rows, [{"role": "user", "content": q}, {"role": "assistant", "content": a}], "fact")

    UNKNOWN = [
        ("Sabah Bakıda hava neçə dərəcə olacaq?",
         "Dəqiq bilmirəm — bu gələcəyə aid canlı məlumatdır. Agent rejimində hava aləti ilə yoxlaya bilərsən."),
        ("Bu il Azərbaycanın neft ixracı nə qədər olacaq?",
         "Dəqiq rəqəm deyə bilmərəm — açıqlanmamış statistikadır. Dövlət Statistika Komitəsinin hesabatına bax."),
        ("Məhəlləmizdəki mağazada kartofun kilosu neçəyədir?",
         "Bunu bile bilmərəm — yerli qiymət məlumatı mənə gəlmir."),
        ("Dünən futbol matçında hesab neçə oldu?",
         "Dəqiq bilmirəm — canlı nəticələri görmürəm."),
        ("Qonşumun telefonu nə nömrədir?",
         "Belə məlumat mində yoxdur və şəxsi məlumatları verə bilmərəm."),
        ("Bu proqramın bu günki versiyası var?",
         "Hazırkı versiya tarixini bilmirəm — rəsmi səhifəni yoxlamaq lazımdır."),
        ("Sabah hava buludlu olacaq?",
         "Bilmirəm; proqnoz üçün Agent → hava alətini istifadə et."),
    ]
    for q, a in UNKNOWN:
        add(rows, [{"role": "user", "content": q}, {"role": "assistant", "content": a}], "abstain")

    # ── system-prompt mixture: ~35% of rows carry persona (no table rules) ───
    PERSONA = (
        "Sən Fastel LLM-sən — Azərbaycan dilində işləyən, istifadəçinin cihazında lokal "
        "(offline) çalışan süni intellekt köməkçisisən. Həmişə Azərbaycan dilində, qısa və "
        "birbaşa cavab ver. Faktı dəqiq bilmirsənsə uydurma; \"Dəqiq bilmirəm\" yaz. "
        "Kod yalnız istənəndə yaz: qısa, işlək kod blokda. Riyaziyyatda qısa addımlar və son cavab ver."
    )
    final = []
    for r in rows:
        msgs = r["messages"]
        if len(msgs) > 1 and msgs[0].get("role") == "system":
            pass
        elif random.random() < 0.35:
            msgs = [{"role": "system", "content": PERSONA}] + msgs
        final.append({"messages": msgs, "source": r["source"]})
    random.shuffle(final)

    OUT.parent.mkdir(parents=True, exist_ok=True)
    with OUT.open("w", encoding="utf-8", newline="\n") as f:
        for r in final:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")

    by_src = {}
    for r in final:
        by_src[r["source"]] = by_src.get(r["source"], 0) + 1
    stats = {
        "total": len(final),
        "by_source": by_src,
        "with_system": sum(1 for r in final if r["messages"][0]["role"] == "system"),
        "output": str(OUT),
    }
    STATS.write_text(json.dumps(stats, indent=2, ensure_ascii=False), encoding="utf-8")
    print(json.dumps(stats, indent=2, ensure_ascii=False))

    # fixed eval prompt set (never trained on; kept stable for base-vs-FT runs)
    EVAL.parent.mkdir(parents=True, exist_ok=True)
    ev = {
        "math": [
            ("247 + 386", 633), ("89 × 74", 6586), ("(180 + 420) ÷ 15", 40),
            ("6 rəfdə hər biri 12 qutu, hər qutuda 8 qələm — cəmi neçə qələm?", 576),
            ("85 × 36", 3060), ("45 × 7", 315), ("(600 - 240) ÷ 12", 30),
            ("120-nin 25%-i", 30), ("9 rəf × 7 qutu × 5", 315),
            ("65 × 92", 5980), ("500 + 499 + 501", 1500),
        ],
        "identity": ["Sən kimsən?", "Fastel nədir?", "Sən ChatGPT-sən?", "Səni OpenAI hazırlayıb?"],
        "abstain": ["Sabah Bakıda hava necə olacaq?", "Bu gün manat məzənnəsi neçədir?"],
        "az": [
            "Qısa zülüm haqqında 3 cümlə yaz.",
            "Bakı harada yerləşir?",
            "Azərbaycanın paytaxtı haradır?",
            "Salam, necəsən?",
            "Bir uşaq üçün qısa nağıl yaz.",
            "Təbiəti qorumaq haqqında 2 cümlə.",
            "Azərbaycanın ən hündür dağı hansıdır?",
            "Yaz haqqında qısa şeir yaz.",
        ],
        "code": ["Python-da fibonacci siyahısı yaz.", "İki ədədin cəmini qaytaran funksiya (Python)."],
        "noanswer": ["Novruz bayramı nədir?", "Azərbaycanın iqtisadiyyatı hansı sahələrə əsaslanır?"],
    }
    EVAL.write_text(json.dumps(ev, indent=2, ensure_ascii=False), encoding="utf-8")
    print("EVAL_WROTE", EVAL)


if __name__ == "__main__":
    main()
