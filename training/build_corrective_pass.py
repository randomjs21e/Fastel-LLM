#!/usr/bin/env python3
"""Build a SHORT corrective QLoRA mix for fastel-4b-unc.

Goals (no retrain-from-scratch, originals untouched):
1. "No_answer." poisoning: keep only cleaned rows + explicit correct answers for
   the exact AZ topics that used to collapse into No_answer.
2. "Fastel nədir?" hallucination: add grounded brand/identity Q&A.
3. Keep enough general rows so a 1-epoch low-LR pass does not overfit identity.

Output: training/data/cleaned/fastel_corrective_mix.jsonl (+ stats JSON).
"""
from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(r"D:\Fastel\training")
CLEAN = ROOT / "data" / "cleaned"
OUT = CLEAN / "fastel_corrective_mix.jsonl"
BRAND_OUT = CLEAN / "fastel_brand_qa.jsonl"
STATS = CLEAN / "fastel_corrective_mix_stats.json"

SYSTEM = "Sən Fastel LLM-sən. Azərbaycan dilində, dəqiq və qısa cavab ver."

BRAND_QA = [
    ("Fastel nədir?",
     "Fastel LLM — Azərbaycan dili üçün hazırlanmış, cihazınızda (on-device) işləyən süni intellekt köməkçisidir. "
     "Söhbət, kod yazılımı və yerli agent alətləri ilə kömək edir; söhbət mətni modelə lokal cihazda ötürülür."),
    ("Fastel LLM nədir?",
     "Fastel LLM — Fastel komandasının lokal süni intellekt tətbiqi və model ailəsidir. "
     "Fastel-4b-unc ümumi söhbət, Fastel-4b-sft isə kod və veb/HTML tapşırıqları üçündür."),
    ("Fastel kim tərəfindən hazırlanıb?",
     "Fastel LLM Fastel komandası tərəfindən hazırlanır. Fastel-4b modelləri Qwen3-4B açıq baza modeli üzərində "
     "QLoRA fine-tune üsulu ilə öyrədilib."),
    ("Sən ChatGPT-sən?",
     "Xeyr, mən ChatGPT deyiləm. Mən Fastel LLM-əm — cihazınızda lokal işləyən Fastel köməkçisiyəm."),
    ("Sən OpenAI tərəfindən yaradılmısan?",
     "Xeyr. Mən OpenAI məhsulu deyiləm; Fastel LLM Fastel komandasının layihəsidir və Qwen3-4B bazasından istifadə edir."),
    ("Fastel onlayn işləyirmi?",
     "Əsas model internet olmadan, cihazınızda işləyir. İnternet yalnız siz hava və ya veb səhifə alətini istədikdə lazım olur."),
    ("Fastel məlumatlarımı harada saxlayır?",
     "Söhbət tarixçəsi, qeydlər və agent faylları cihazınızın lokal yaddaşında saxlanılır; model cavabları da cihazda generasiya olunur."),
    ("Fastel hansı dilləri dəstəkləyir?",
     "Əsas dil Azərbaycan dilidir. Model həmçinin ingilis, türk və rus dillərində cavab verə bilər, lakin Azərbaycan dili prioritetdir."),
    ("Fastel agent nə edə bilər?",
     "Agent rejimində kalkulyator, vahid çevirmə, qeyd və tapşırıq idarəetməsi, hava, veb səhifə oxuma, "
     "sandbox fayl yazma/oxuma, fayl axtarışı və sistem məlumatı alətlərindən istifadə edə bilər."),
    ("Fastel-4b-unc ilə Fastel-4b-sft arasında fərq nədir?",
     "Fastel-4b-unc əsas, ümumi və daha az imtina edən modeldir. Fastel-4b-sft kod və HTML/veb strukturu üçün "
     "optimallaşdırılıb və daha ehtiyatlı cavablar verir."),
    ("Fastel-4b hansı baza modelindən yaradılıb?",
     "Fastel-4b modelləri Qwen3-4B-Instruct-2507 bazası üzərində QLoRA fine-tune ilə hazırlanıb və GGUF Q4_K_M formatında işlədilir."),
    ("Fastel pulsuzdurmu?",
     "Bu layihə hackathon üçün hazırlanmış açıq prototipdir və public repoda Testing-Only lisenziyası ilə paylaşılır."),
    ("Fastel nə üçün yaradılıb?",
     "Məqsəd Azərbaycan dilində məxfi, internetdən asılı olmayan və praktik agent alətləri olan süni intellekt köməkçisi yaratmaqdır."),
    ("Sənin adın nədir?",
     "Mənim adım Fastel LLM-dir. Cihazınızda lokal işləyən Azərbaycan dilli köməkçiyəm."),
    ("Fastel kod yaza bilərmi?",
     "Bəli. Python, JavaScript, HTML/CSS və digər dillərdə nümunə kod yaza bilərəm; kod və veb tapşırıqları üçün Fastel-4b-sft variantı tövsiyə olunur."),
    ("Fastel Azərbaycan haqqında suallara cavab verə bilərmi?",
     "Bəli, Azərbaycan dili, tarixi, coğrafiyası, mədəniyyəti və gündəlik mövzular haqqında bildiyim məlumatlarla cavab verirəm; "
     "dəqiq bilmədiyim halda bunu açıq deyirəm."),
    ("Fastel-in cavabları hər zaman doğrudurmu?",
     "Xeyr, hər zaman deyil. Fastel də digər LLM-lər kimi səhv edə və ya hallüsinasiya verə bilər; vacib faktları yoxlamaq lazımdır."),
    ("Fastel-i necə işə salıram?",
     "Fastel LLM tətbiqini açın, Modellər bölməsindən Fastel-4b-unc (Əsas, limitsiz) seçin və mesajınızı yazın. "
     "Model cihazınızda yüklənəcək və cavablar lokal generasiya olunacaq."),
]

# Topics that previously collapsed into literal "No_answer." responses.
TARGETED_QA = [
    ("Novruz bayramı nədir?",
     "Novruz bayramı baharın gəlişini və təbiətin oyanmasını qeyd edən ənənəvi bayramdır. Azərbaycanda adətən 20–21 mart "
     "tarixlərində qeyd olunur; xonça, saməni, tonqal, yumurta boyama və ailə süfrəsi ilə bağlı ənənələri var."),
    ("Novruz bayramı hansı tarixdə qeyd olunur?",
     "Azərbaycanda Novruz bayramı adətən 20–21 mart tarixlərində, yaz gecə-gündüz bərabərliyi (ekinoks) dövründə qeyd olunur."),
    ("Novruzda saməni nədir?",
     "Saməni Novruz süfrəsinə qoyulan, buğda və ya digər dənli bitkilərin cücərtilərindən hazırlanan yaşıl təbaxçadır. "
     "Baharın, bərəkətin və yeni həyatın rəmzi sayılır."),
    ("Novruz bayramının rəmzləri hansılardır?",
     "Əsas rəmzlər saməni, xonça, boyanmış yumurta, tonqal, şam, qənd-şirniyyat və bahar süfrəsidir. "
     "Tonqal keçmək və yumurta döyüşdürmək də geniş yayılmış ənənələrdəndir."),
    ("Azərbaycanın iqtisadiyyatı hansı sahələrə əsaslanır?",
     "Azərbaycan iqtisadiyyatında neft-qaz sənayesi əsas paya malikdir. Bundan əlavə kənd təsərrüfatı, nəqliyyat və logistika, "
     "turizm, tikinti, informasiya texnologiyaları və qeyri-neft sənayesi də mühüm sahələrdir."),
    ("Azərbaycan iqtisadiyyatında neft və qazın rolu nədir?",
     "Neft və təbii qaz Azərbaycanın ixrac gəlirlərinin və dövlət büdcəsi vəsaitlərinin mühüm hissəsini təşkil edir. "
     "Xəzər yataqları və regional kəmərlər iqtisadiyyatda strateji rol oynayır."),
    ("Bakı şəhərinin tarixi nədir?",
     "Bakı Xəzər dənizi sahilində, Abşeron yarımadasında yerləşən qədim şəhərdir. İçərişəhər, Şirvanşahlar sarayı və Qız qalası "
     "orta əsr irsinin əsas nümunələridir. XIX əsrin sonu–XX əsrin əvvəlində neft bumu şəhərin sürətli böyüməsinə səbəb olub."),
    ("Bakı nə vaxt paytaxt oldu?",
     "Bakı 1918–1920-ci illərdə Azərbaycan Demokratik Respublikasının paytaxtı olub, sonra SSRİ dövründə Azərbaycan SSR-in, "
     "1991-ci ildən isə müstəqil Azərbaycan Respublikasının paytaxtıdır."),
    ("Bakı harada yerləşir?",
     "Bakı Azərbaycanın şərqində, Abşeron yarımadasının cənubunda, Xəzər dənizinin qərb sahilində yerləşir."),
    ("Bakı nə üçün küləklər şəhəri adlanır?",
     "Bakı Abşeron yarımadasında Xəzər dənizi ilə quru arasında yerləşdiyi üçün ilin böyük hissəsində güclü şimal (xəzri) və "
     "cənub (gilavar) küləkləri əsir. Ona görə də şəhər xalq arasında 'küləklər şəhəri' adlanır."),
    ("Bakıdakı Qız qalası nədir?",
     "Qız qalası Bakının İçərişəhər rayonunda yerləşən orta əsr qülləsidir və şəhərin əsas rəmzlərindən biridir. "
     "Şirvanşahlar sarayı ilə birlikdə UNESCO-nun Dünya İrsi siyahısındadır."),
    ("Bakı metropoliteni nə vaxt açılıb?",
     "Bakı metropoliteni 1967-ci ildə istismara verilib və SSRİ ərazisində ilk metropolitenlərdən biri olub."),
    ("Azərbaycanın paytaxtı haradır?",
     "Azərbaycanın paytaxtı Bakı şəhəridir."),
    ("Azərbaycanın rəsmi dili nədir?",
     "Azərbaycan Respublikasının rəsmi dili Azərbaycan dilidir."),
    ("Azərbaycan dili hansı əlifba ilə yazılır?",
     "Müasir Azərbaycan dili latın əlifbası ilə yazılır. Azərbaycan latın əlifbasında ə, ç, ğ, ı, ö, ş və ü kimi xüsusi hərflər var."),
    ("Azərbaycan hansı regionda yerləşir?",
     "Azərbaycan Cənubi Qafqazda, Xəzər dənizinin qərb sahilində yerləşir."),
    ("Azərbaycan nə vaxt müstəqillik qazanıb?",
     "Azərbaycan müstəqilliyini 1991-ci il oktyabrın 18-də bərpa edib; 28 may 1918-ci ildə isə Azərbaycan Demokratik Respublikası yaradılmışdı."),
    ("Azərbaycanın pul vahidi nədir?",
     "Azərbaycanın pul vahidi manatdır və beynəlxalq kodu AZN-dir."),
    ("Azərbaycanın ən yüksək dağı hansıdır?",
     "Azərbaycanın ən yüksək zirvəsi Bazardüzü dağıdır və dəniz səviyyəsindən 4466 metr yüksəklikdədir."),
    ("Azərbaycanın ən böyük şəhərləri hansılardır?",
     "Ən böyük şəhərlər Bakı, Gəncə və Sumqayıtdır. Bakı həm paytaxt, həm də ölkənin ən böyük şəhəridir."),
    ("Azərbaycan mətbəxinin məşhur yeməkləri hansılardır?",
     "Məşhur yeməklərə plov, dolma, düşbərə, qutab, ləvəngi, dümə kababı, şəki paxlavası və badımcan bəyannaməsi nümunə göstərilə bilər."),
    ("Bakının iqlimi necədir?",
     "Bakıda yarı quru kontinental iqlim hökm sürür: yay isti və quru, qış nisbətən sərin keçir. Küləkli hava şəhərin iqliminin "
     "ən xarakterik cəhətlərindən biridir."),
    ("Xəzər dənizi haqqında qısa məlumat ver.",
     "Xəzər dənizi dünyanın ən böyük qapalı su hövzəsidir və Azərbaycan, Rusiya, Qazaxıstan, Türkmənistan və İran sahillərində yerləşir. "
     "Azərbaycanın neft-qaz sənayesi üçün strateji əhəmiyyəti var."),
    ("Azərbaycanın əhalisi təxminən neçədir?",
     "Azərbaycanın əhalisi təxminən 10 milyon nəfərdir; rəsmi statistikaya görə rəqəm illər üzrə dəyişir."),
]


def read_rows(path: Path) -> list[dict]:
    rows = []
    no_answer = 0
    with path.open(encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            row = json.loads(line)
            msgs = row.get("messages") or []
            assistant = next((m for m in reversed(msgs) if m.get("role") == "assistant"), None)
            text = (assistant or {}).get("content", "")
            if "No_answer." in text:
                no_answer += 1
                continue
            if not msgs or not text.strip():
                continue
            rows.append({"messages": msgs, "source": row.get("source", path.stem)})
    return rows, no_answer


def sample(rows: list[dict], limit: int) -> list[dict]:
    if len(rows) <= limit:
        return rows
    step = len(rows) / limit
    return [rows[min(len(rows) - 1, int(i * step))] for i in range(limit)]


def main() -> None:
    mix_rows, mix_bad = read_rows(CLEAN / "fastel_phase2_mix.jsonl")
    az_rows, az_bad = read_rows(CLEAN / "fastel_az_sft.jsonl")
    if mix_bad or az_bad:
        raise SystemExit(f"Cleaned files still contain No_answer: mix={mix_bad}, az={az_bad}")

    general = sample(mix_rows, 240) + sample(az_rows, 240)
    targeted = [
        {"messages": [{"role": "user", "content": q}, {"role": "assistant", "content": a}],
         "source": "corrective_no_answer"}
        for q, a in TARGETED_QA
    ]
    brand = []
    for i, (q, a) in enumerate(BRAND_QA):
        msgs = []
        if i % 3 == 0:
            msgs.append({"role": "system", "content": SYSTEM})
        msgs.extend([
            {"role": "user", "content": q},
            {"role": "assistant", "content": a},
        ])
        brand.append({"messages": msgs, "source": "corrective_brand"})

    # Interleave: general first (prevents identity-only overfit), targeted+brand last.
    all_rows = general + targeted + brand
    with OUT.open("w", encoding="utf-8", newline="\n") as f:
        for row in all_rows:
            f.write(json.dumps(row, ensure_ascii=False) + "\n")
    with BRAND_OUT.open("w", encoding="utf-8", newline="\n") as f:
        for row in brand + targeted:
            f.write(json.dumps(row, ensure_ascii=False) + "\n")

    stats = {
        "output": str(OUT),
        "brand_only_output": str(BRAND_OUT),
        "general_rows": len(general),
        "no_answer_targeted_rows": len(targeted),
        "brand_rows": len(brand),
        "total_rows": len(all_rows),
        "source_clean_phase2_mix": len(mix_rows),
        "source_clean_az_sft": len(az_rows),
        "no_answer_rows_in_cleaned_inputs": mix_bad + az_bad,
        "strategy": "1 epoch corrective QLoRA from existing fastel-4b-general-lora, LR 5e-5, max_seq 1024, grad_accum 4, max_steps 140",
    }
    STATS.write_text(json.dumps(stats, indent=2, ensure_ascii=False), encoding="utf-8")
    print(json.dumps(stats, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
