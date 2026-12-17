# Fastel LLM — UI screenshots (desktop, Windows, 17 Dec 2026)

Bütün şəkillər tətbiqin real işləyən Windows versiyasından götürülüb
(`dist/Fastel-LLM-v0.3.0/FastelLLM.exe`, dark monoxrom UI, 1456×845).
Video təqdimatı üçün sərbəst istifadə oluna bilər.

| Fayl | Ekran | Nə görünür |
|---|---|---|
| `01-home.png` | Xoş gəlmisiniz / boş söhbət | Cihaza uyğun tövsiyə olunan model (Edge0-8B-A1B, "Rahat işləyir"), sol paneldə söhbət tarixçəsi, "Modellər / Benchmark / Ayarlar" naviqasiyası |
| `02-models.png` | Modellər (Model Hub) | Cihaz kartı ("Windows kompüter", 15 GB RAM, tövsiyə), filtrlər (Hamısı, Sensursuz, Cihazıma uyğun, AZ/TR/RU/EN), 11 model kartı: badge-lər (Rahat işləyir, 4B, 2.3 GB, 4+ GB RAM, AZ·EN·TR·RU, lisenziya, ~9–22 tok/s), HF linki, "Aç və söhbətə başla" / "Quraşdırılıb" |
| `03-benchmark.png` | Benchmark | "Cihazınızda sürət testi" paneli + "Cihazda ölçülmüş nəticələr" cədvəli (Edge0-8B GPU 40.6 tok/s, Gemma 3 4B GPU 41.7 tok/s, Qwen2.5-1.5B GPU 67.2 tok/s, CPU sətirləri, RSS/limit) |
| `04-settings.png` | Ayarlar | Performans: RAM limiti (Avtomatik / 1.5 / 2 / 3 GB / Limitsiz), kontekst pəncərəsi (2K/4K/8K), yaradıcılıq slayderi, modellər qovluğu, Hugging Face token, Agent rejimi bölməsi |
| `05-chat.png` | Söhbət | Azərbaycanca real söhbət ("salam", "necəsən?", "bir şeir yaz" → şeir), istifadəçi balonları sağda, Fastel cavabları solda, model göstəricisi başlıqda |
| `06-chat-agent-mode.png` | Söhbət + Agent rejimi | Sağ yuxarıdakı "Agent" düyməsi aktiv vəziyyətdə (lokal agent rejimi: sistem, fayl və Python alətləri) |

Qeyd: `03-benchmark.png`-dəki rəqəmlər tətbiqin daxilində saxlanılan köhnə
(2 GB working-set limitli) referans ölçmələrdir; limitsiz vahid matrisa
rəqəmləri üçün `benchmarks/REPORT.md` bölmə 10-a bax.
