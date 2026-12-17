# Fastel LLM — UI screenshots (desktop, Windows, 17 Dec 2026)

Bütün şəkillər tətbiqin real işləyən Windows versiyasından götürülüb
(`dist/Fastel-LLM-v0.3.0/FastelLLM.exe`, dark monoxrom UI, 1456×845).
Video təqdimatı üçün sərbəst istifadə oluna bilər.

| Fayl | Ekran | Nə görünür |
|---|---|---|
| `01-home.png` | Xoş gəlmisiniz | Cihaza uyğun tövsiyə olunan model (Edge0-8B-A1B, "Rahat işləyir"), sol paneldə söhbət tarixçəsi, "Modellər / Benchmark / Ayarlar" naviqasiyası, "15 GB RAM · 16 nüvə · 5 GB boş" statusu |
| `02-chat-new.png` | Yeni söhbət | Qwen3-4B-Instruct-2507 yüklənmiş vəziyyətdə: "Sizə necə kömək edə bilərəm?", hazır sual çipləri (Siyahıdakı cüt ədədləri seç · Mətni qısaca izah et · 17 × 23 neçədir?), "Offline · bu cihazda" göstəricisi |
| `03-chat-agent.png` | Agent rejimi | "Agent" düyməsi aktiv: model çipi "Agent aktiv", izah sətri və agent çipləri ("Sistem məlumatını göstər", "Qovluğu göstər") |
| `04-chat-math.png` | Söhbət (2 sual-cavab) | Real model cavabları: `17 × 23 = (10 + 7) × 23 = … = 391` və `48 × 25 = (50 − 2) × 25 = … = 1200`; cavab altında sürət göstəricisi **30.4 tok/s · 0.72 s** |
| `05-model-picker.png` | Model seçimi | Alt paneldə quraşdırılmış 8 modelin siyahısı (ad, kvant, ölçü), seçilmiş modelin yanında ✓ |
| `06-models.png` | Modellər (Model Hub) | Cihaz kartı (Windows kompüter, 15 GB RAM, tövsiyə), filtrlər (Hamısı, Sensursuz, Cihazıma uyğun, AZ/TR/RU/EN), 11 model kartı: badge-lər (Rahat işləyir, 4B, 2.3 GB, 4+ GB RAM, AZ·EN·TR·RU, lisenziya, ~9–22 tok/s), HF linki, "Aç və söhbətə başla" / "Quraşdırılıb" |
| `07-benchmark.png` | Benchmark | "Cihazınızda sürət testi" paneli + "Cihazda ölçülmüş nəticələr" cədvəli (Edge0-8B GPU 40.6 tok/s, Gemma 3 4B GPU 41.7 tok/s, Qwen2.5-1.5B GPU 67.2 tok/s, CPU sətirləri, RSS/limit) |
| `08-settings.png` | Ayarlar | Performans: RAM limiti (Avtomatik / 1.5 / 2 / 3 GB / Limitsiz), kontekst pəncərəsi (2K/4K/8K), yaradıcılıq slayderi (0.70), modellər qovluğu, Benchmark tarixçəsi, Hugging Face token, Agent rejimi bölməsi |
| `09-chat-html-code.png` | Kod yazdırma | Qwen3-4B-Instruct-2507 "HTML, CSS və JavaScript ilə tək faylda işləyən, qara temalı müasir kalkulyator tətbiqi yaz." tapşırığına tam HTML faylını yazır; altında **48.6 tok/s · 2.63 s** |
| `10-code-and-result.png` | Kod + nəticə (birləşmiş) | Solda Fastel LLM çatı, sağda həmin kodun Chrome-da açılmış real nəticəsi (qara temalı kalkulyator, 7 × 8 = 56 yoxlanılıb) |

Qeyd: `07-benchmark.png`-dəki rəqəmlər tətbiqin daxilində saxlanılan köhnə
(2 GB working-set limitli) referans ölçmələrdir; limitsiz vahid matrisa
rəqəmləri üçün `benchmarks/REPORT.md` bölmə 10-a bax.

`demo/calculator.html` — modelin yazdığı HTML faylı (headless Chrome-da yoxlanılıb: 7 × 8 = 56).
