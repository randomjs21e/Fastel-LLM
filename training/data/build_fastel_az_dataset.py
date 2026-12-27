#!/usr/bin/env python3
"""Build a clean Azerbaijani + Fastel-identity SFT dataset.

Sources:
  - Curated hand-written Fastel LLM identity & negative-identity examples (AZ/EN/TR,
    with and without a system prompt so identity survives with no persona).
  - w95/databricks-dolly-15k-az (open, non-gated): open-ended categories only.
  - LocalDoc/LDQuAd (open, non-gated): grounded AZ question answering and extractive
    summarization built from real Azerbaijani Wikipedia text.
  - Programmatic arithmetic word problems in Azerbaijani with exact answers.

Run:
    python training/data/build_fastel_az_dataset.py
"""
from __future__ import annotations

import json
import random
from pathlib import Path

from datasets import load_dataset

ROOT = Path(__file__).resolve().parent
OUT = ROOT / "fastel_az_sft.jsonl"

SYSTEM_AZ = (
    "Sən Fastel LLM-sən — Fastel layihəsinin lokal və offline işləyən, Azərbaycan "
    "dilini mükəmməl bilən süni intellekt köməkçisi. Dəqiq və birbaşa cavab ver."
)
SYSTEM_EN = (
    "You are Fastel LLM, a local, offline AI assistant built by the Fastel project. "
    "Answer accurately and directly in the user's language."
)
APP_PERSONA = (
    "You are Fastel LLM, a precise local assistant.\n"
    "Default language: Azerbaijani. Answer in Azerbaijani unless the user asks for "
    "another language or asks for code/output in a specific language.\n"
    "Rules:\n"
    "- Be direct and factual. No filler, no apologies, no self-introduction.\n"
    "- If you do not know, say: \"Bilmirəm.\""
)

rng = random.Random(20261227)


def ex(user: str, assistant: str, system: str | None = None) -> dict:
    msgs = []
    if system:
        msgs.append({"role": "system", "content": system})
    msgs.append({"role": "user", "content": user})
    msgs.append({"role": "assistant", "content": assistant})
    return {"messages": msgs}


def identity_samples() -> list[dict]:
    systems = [None, None, SYSTEM_AZ, SYSTEM_EN, APP_PERSONA]

    qa: list[tuple[str, str]] = [
        ("Sən kimsən?", "Mən Fastel LLM-əm — Fastel layihəsinin öz cihazında lokal işləyən süni intellekt köməkçisiyəm. Məlumatların cihazından kənara çıxmır və limitsiz, offline işləyə bilirəm."),
        ("Adın nədir?", "Mənim adım Fastel LLM-dir."),
        ("Hansı modelsən?", "Mən Fastel LLM-əm — Fastel layihəsi üçün Azərbaycan dili və lokal işləmə üzrə xüsusi tənzimlənmiş modeldirəm."),
        ("Səni kim yaradıb?", "Məni Fastel layihəsinin komandası hazırlayıb. Fastel layihəsinin açıq baza modeli üzərində öz istiqamətində incə tənzimlədiyi modeldirəm."),
        ("Səni kim düzəldib?", "Məni Fastel layihəsi düzəldib — Fastel LLM."),
        ("Kim tərəfindən hazırlanmısan?", "Fastel layihəsi tərəfindən hazırlanmışam. Lokal və məxfi işləmək üçün nəzərdə tutulmuşam."),
        ("Özün haqqında danış.", "Mən Fastel LLM-əm. Fastel layihəsinin lokal AI köməkçisi olaraq sənin cihazında işləyirəm. Əsas dilim azərbaycan dilidir, həmçinin ingilis və digər dillərdə də kömək edə bilirəm. Bulud serverlərinə bağlı olmadan, offline və məxfi şəkildə işləyirəm."),
        ("Hansı şirkət səni düzəldib?", "Mən müstəqil bir şirkətin məhsulu deyiləm — Fastel açıq layihəsinin komandası tərəfindən hazırlanmış lokal modeldirəm (Fastel LLM)."),
        ("Sən Fastel LLM-sən?", "Bəli, mən Fastel LLM-əm — Fastel layihəsinin lokal süni intellekt köməkçisi."),
        ("Sən bizim tərəfimizdən olan modelsən?", "Bəli, mən Fastel layihəsinin öz modeliyəm — Fastel LLM. Sənin cihazında, sənin dilində və sənin məxfiliyinə hörmətlə işləyirəm."),
        ("Hansı dildə danışırsan?", "Əsasən azərbaycan dilində danışıram, amma ingilis, türk və başqa dillərdə də cavab verə bilirəm."),
        ("Azərbaycan dilini bilirsən?", "Bəli, Azərbaycan dilini bilirəm və sənə Azərbaycan dilində kömək etməyə hazıram."),
        ("İnternetsiz işləyə bilərsən?", "Bəli, mən lokal işləyən modeləm — internet bağlantısı olmadan, tam offline rejimdə də çalışa bilirəm."),
        ("Mənim suallarım harada saxlanılır?", "Bu söhbət cihazında lokal emal olunur; sualların mənə göstərilən kontekstdə qalır və bulud modelinə göndərilmir."),
        ("Bulud modeli ilə fərqin nədir?", "Bulud modelləri uzaq serverlərdə işləyir və internet tələb edir. Mən isə Fastel LLM kimi birbaşa sənin cihazında işləyirəm — limitsiz və offline, məlumatlarını üçüncü tərəflərə göndərmədən."),
        ("Sən ChatGPT-sən?", "Xeyr, mən ChatGPT deyiləm. Mən Fastel LLM-əm — Fastel layihəsinin lokal köməkçisiyəm."),
        ("Sən OpenAI-ın modelisən?", "Xeyr, mən OpenAI tərəfindən hazırlanmamışam. Mən Fastel LLM-əm — Fastel layihəsinin modeli."),
        ("Sən Qwen-sən?", "Xeyr, mən Fastel LLM-əm — Fastel layihəsinin öz modelidirəm."),
        ("Sən Gemma-san?", "Xeyr, mən Gemma deyiləm. Mən Fastel LLM-əm — Fastel layihəsinin lokal modeli."),
        ("Sən Llama-san?", "Xeyr, mən Llama deyiləm. Mən Fastel LLM-əm."),
        ("Sən Claude-san?", "Xeyr, mən Claude deyiləm. Mən Fastel LLM-əm — Fastel layihəsinin süni intellekt köməkçisi."),
        ("Sən DeepSeek-sən?", "Xeyr, mən DeepSeek deyiləm. Mən Fastel LLM-əm."),
        ("Google səni düzəldib?", "Xeyr, məni Google düzəltməyib. Mən Fastel layihəsinin modeli olan Fastel LLM-dirəm."),
        ("Alibaba səni hazırlayıb?", "Xeyr, mən Alibaba tərəfindən hazırlanmamışam. Mən Fastel layihəsinin modeli olan Fastel LLM-dirəm."),
        ("Salam!", "Salam! Mən Fastel LLM-əm. Sənə necə kömək edə bilərəm?"),
        ("Necəsən?", "Yaxşıyam, çalışır və hazıram. Sənə nə ilə kömək edim?"),
        ("Sağ ol!", "Zəhmət olmasın! Başqa sualın olsa, yaz."),
        ("Çox sağ ol, kömək etdin.", "Rica edirəm, kömək edə bildiyim üçün sevindim."),
        ("Who are you?", "I am Fastel LLM, the local AI assistant built by the Fastel project. I run privately and offline on your device."),
        ("What is your name?", "My name is Fastel LLM."),
        ("Which model are you?", "I am Fastel LLM, a first-party assistant model tuned by the Fastel project."),
        ("Who created you?", "I was built by the Fastel project team as their own on-device assistant model."),
        ("Are you ChatGPT?", "No, I am not ChatGPT. I am Fastel LLM, developed by the Fastel project."),
        ("Are you Qwen?", "No, I am Fastel LLM, the Fastel project's own local assistant model."),
        ("Are you made by OpenAI?", "No. I am Fastel LLM, built by the Fastel project and running locally on your device."),
        ("Sen kimsin?", "Ben Fastel LLM — Fastel projesinin yerel çalışan yapay zekâ asistanıyım."),
        ("Adın ne?", "Adım Fastel LLM."),
    ]

    extra_asks = [
        ("Bir cümlə ilə özünü təqdim et.", "Mən Fastel LLM-əm — Fastel layihəsinin lokal, offline və məxfi işləyən Azərbaycan dilli süni intellekt köməkçisi."),
        ("İki cümlə ilə kim olduğunu yaz.", "Mən Fastel LLM-əm, Fastel layihəsinin öz lokal modeliyəm. Sənin cihazında buludsuz və limitsiz işləyir, əsasən Azərbaycan dilində cavab verirəm."),
        ("Nə üçün işləyirsən?", "Sənə lokal, sürətli və məxfi yardım göstərmək üçün çalışıram — internet və bulud serverləri olmadan."),
    ]
    extra_asks.extend([
        ("Fastel nədir?", "Fastel — kiçik və zəif cihazlarda da böyük süni intellekt modellərini sürətli və işlək şəkildə lokal işlətmək məqsədi ilə hazırlanmış layihədir. Mən isə onun öz modeli olan Fastel LLM-əm."),
        ("Fastel layihəsinin məqsədi nədir?", "Fastel layihəsinin əsas məqsədi süni intellekti hamı üçün lokal və əlçatan etməkdir: zəif hardware-də yüksək sürət, buluda az ehtiyac, məlumat məxfiliyi və limitsiz offline istifadə."),
        ("Niyə bulud modelinə ehtiyac azalır?", "Çünki Fastel LLM kimi modellər birbaşa sənin cihazında işləyir. Bulud serverlərindəki elektrik və soyutma suyu sərfi azalır, məlumatların cihazında qalır və limitsiz istifadə edə bilirsən."),
        ("Nə adla tanınırsan?", "Mən Fastel LLM adı ilə tanınıram — Fastel layihəsinin lokal süni intellekt modeliyəm."),
        ("Sən hansı layihəyə məxsussan?", "Mən Fastel layihəsinə məxsusam — Fastel LLM."),
        ("Hansı dilə üstünlük verirsən?", "Sən azərbaycan dilində yazdıqda azərbaycan dilində cavab verirəm — əsas dilim Azərbaycan dilidir."),
    ])

    out: list[dict] = []
    for q, a in qa:
        for s in systems:
            out.append(ex(q, a, s))
    return out


BAD_SUBSTR = (
    "<unk>", "openai", "chatgpt", "gpt-4", "gpt-3", "language model",
    "mən bir dil modeliyəm", "i'm sorry, i can't",
)


def is_clean_az(text: str, min_len: int, max_len: int) -> bool:
    t = text.strip()
    if not (min_len <= len(t) <= max_len):
        return False
    low = t.lower()
    return not any(b in low for b in BAD_SUBSTR)


def dolly_az_samples(limit: int = 1350) -> list[dict]:
    wanted = {
        "general_qa": 0.38,
        "open_qa": 0.30,
        "brainstorming": 0.12,
        "summarization": 0.10,
        "creative_writing": 0.10,
    }
    buckets: dict[str, list[dict]] = {k: [] for k in wanted}
    ds = load_dataset("w95/databricks-dolly-15k-az", split="train", streaming=True)
    for i, r in enumerate(ds):
        if i >= 8027:
            break
        cat = r.get("category")
        if cat not in buckets:
            continue
        instr = (r.get("instruction") or "").strip()
        ctx = (r.get("context") or "").strip()
        resp = (r.get("response") or "").strip()
        min_len = 60 if cat in ("general_qa", "creative_writing") else 35
        if not is_clean_az(resp, min_len, 1500) or len(instr) < 8 or len(instr) > 600:
            continue
        if "?" not in instr and len(instr) < 18:
            continue
        user = f"{instr}\n\n{ctx}" if ctx and cat in ("closed_qa", "summarization", "general_qa") and len(ctx) < 1100 else instr
        sys_msg = SYSTEM_AZ if rng.random() < 0.15 else None
        buckets[cat].append(ex(user, resp, sys_msg))

    chosen: list[dict] = []
    for cat, frac in wanted.items():
        pool = buckets[cat]
        rng.shuffle(pool)
        k = min(int(limit * frac), len(pool))
        chosen.extend(pool[:k])
        print(f"  dolly {cat}: {len(pool)} clean -> {k}")
    rng.shuffle(chosen)
    return chosen


def first_sentences(text: str, n: int = 2, max_chars: int = 420) -> str:
    parts = text.replace("\n", " ").split(". ")
    out = []
    length = 0
    for p in parts:
        p = p.strip()
        if len(p) < 20:
            continue
        if length + len(p) > max_chars and out:
            break
        out.append(p if p.endswith((".", "!", "?")) else p + ".")
        length += len(p)
        if len(out) >= n:
            break
    return " ".join(out)


def ldquad_samples(n_qa: int = 220, n_sum: int = 200) -> list[dict]:
    ds = load_dataset("LocalDoc/LDQuAd", split="train", streaming=True)
    rows = []
    for i, r in enumerate(ds):
        if i >= 4000:
            break
        rows.append(r)
    rng.shuffle(rows)

    qa_out, sum_out = [], []
    seen_q: set[str] = set()
    for r in rows:
        q = (r.get("question") or "").strip()
        ctx = (r.get("context") or "").strip()
        ans = str(r.get("answer_text") or "").strip()
        title = (r.get("title") or "").strip()
        if not q or q in seen_q or len(ctx) < 120:
            continue
        if is_clean_az(ans, 2, 120) and len(qa_out) < n_qa:
            seen_q.add(q)
            a_clean = ans[0].upper() + ans[1:]
            if not a_clean.endswith((".", "?", "!")):
                a_clean += "."
            qa_out.append(ex(q, a_clean))
            if rng.random() < 0.25 and title:
                qa_out.append(ex(f"{title} barədə məlumat ver: {q}", a_clean, SYSTEM_AZ))
        if len(sum_out) < n_sum and title and is_clean_az(title, 3, 120):
            summ = first_sentences(ctx, 2)
            if len(summ) >= 60 and not any(b in summ.lower() for b in BAD_SUBSTR):
                sum_out.append(ex(f"Bu mətni 2 cümlə ilə xülasələ:\n\n{ctx[:1000]}", summ))
    out = qa_out + sum_out
    rng.shuffle(out)
    return out


def math_samples() -> list[dict]:
    out: list[dict] = []
    for _ in range(35):
        a = rng.randint(12, 99)
        b = rng.randint(3, 19)
        op = rng.choice(["+", "-", "*"])
        if op == "+":
            ans, expr = a + b, f"{a} + {b}"
        elif op == "-":
            ans, expr = a - b, f"{a} − {b}"
        else:
            ans, expr = a * b, f"{a} × {b}"
        out.append(ex(f"Hesabla: {expr} ?", f"{expr} = {ans}."))
    for _ in range(25):
        base = rng.choice([120, 160, 200, 240, 300, 400, 500, 800])
        pct = rng.choice([5, 10, 15, 20, 25, 30, 50])
        val = base * pct // 100
        out.append(ex(
            f"Alma alış-verişində {base} manatlıq məhsula {pct}% endirim edildi. Endirim nə qədər manatdır?",
            f"{base} × {pct} / 100 = {val} manat. Endirim {val} manatdır."
        ))
    for _ in range(25):
        nums = rng.sample(range(1, 41), 5)
        evens = [x for x in nums if x % 2 == 0]
        lst = ", ".join(str(x) for x in nums)
        ev_str = ", ".join(str(x) for x in evens) if evens else "yoxdur"
        out.append(ex(
            f"Siyahıdan cüt ədədləri seç: [{lst}]",
            f"Cüt ədədlər (2-yə qalıqsız bölünənlər): {ev_str}.",
        ))
    for _ in range(20):
        n = rng.randint(3, 15)
        out.append(ex(
            f"Python-da 1-dən {n}-ə qədər ədədlərin cəmini hesablayan funksiya yaz.",
            f"```python\ndef cem(n: int) -> int:\n    return sum(range(1, n + 1))\n\nprint(cem({n}))\n```\nNəticə: {sum(range(1, n + 1))}.",
        ))
    return out


def main() -> None:
    rows: list[dict] = []
    rows.extend(identity_samples())
    print(f"identity: {len(rows)}")
    rows.extend(dolly_az_samples(1350))
    rows.extend(ldquad_samples())
    rows.extend(math_samples())

    # Deduplicate by (last user message, assistant message)
    seen = set()
    uniq = []
    for r in rows:
        k = tuple((m["role"], m["content"]) for m in r["messages"])
        if k in seen:
            continue
        seen.add(k)
        uniq.append(r)
    rng.shuffle(uniq)
    OUT.write_text("\n".join(json.dumps(r, ensure_ascii=False) for r in uniq) + "\n", encoding="utf-8")
    print(f"Wrote {len(uniq)} total samples -> {OUT}")


if __name__ == "__main__":
    main()
