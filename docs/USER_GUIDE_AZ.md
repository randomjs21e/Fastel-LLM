# Fastel LLM — İstifadəçi Bələdçisi

Fastel LLM cihazınızda **offline** işləyən süni intellekt tətbiqidir. Mesajlarınız,
modellər və söhbətlər cihazınızdan çıxmır.

## 1. Proqramı açmaq

- Windows: `FastelLLM.exe` faylına iki dəfə klikləyin.
  (Portativ qovluq: `FastelLLM-Windows/FastelLLM.exe`)
- İlk açılışda cihazınız yoxlanılır və sizə uyğun model tövsiyə olunur.

## 2. Model seçimi

Tətbiqin **Modellər** bölməsində 12 kurasiyalı model göstərilir. Yuxarıdakı
filtrlərlə seçim edə bilərsiniz: **Hamısı**, **Sensorsuz**, **Cihazıma uyğun**,
**AZ**, **TR**, **RU**, **EN**. Hər kartda Hugging Face repo adı, ölçü, dil
dəstəyi, lisenziya və sizin cihazınız üçün nəticə (məs. “Rahat işləyir”,
“Yavaş ola bilər”, “Yer çatışmır”) göstərilir.

| Model | Ölçü (Q4_K_M) | Kimə uyğundur | Qeyd |
|---|---|---|---|
| Gemma 3 4B | 2.49 GB | 4 GB+ RAM | Tövsiyə olunan: zəif cihazlar, 140 dil |
| Qwen3-4B-Instruct-2507 | 2.50 GB | 6 GB+ RAM | Tövsiyə olunan: riyaziyyat və kod |
| Edge0-8B-A1B | 4.82 GB | 8 GB+ RAM | Tövsiyə olunan MoE, 2 GB aşağı-RAM rejimi |
| Qwen3-30B-A3B-abliterated | 18.56 GB | 12 GB+ RAM, 20 GB+ boş yer | Tövsiyə olunan, sensorsuz MoE |
| Qwen2.5-1.5B-Instruct | 1.12 GB | 4 GB+ RAM | Ən kiçik rəsmi model |
| Qwen2.5-1.5B-abliterated | 0.99 GB | 3 GB+ RAM | Sensorsuz, çox zəif cihazlar |
| Qwen3-4B-2507-abliterated | 2.50 GB | 6 GB+ RAM | Sensorsuz 4B |
| Gemma 3 4B abliterated | 2.49 GB | 4 GB+ RAM | Sensorsuz Gemma |
| Qwen3-8B-abliterated-v2 | 5.03 GB | 8 GB+ RAM | Sensorsuz güclü 8B |
| Turkish-Llama-8B-Instruct | 4.92 GB | 8 GB+ RAM | Türk dili üçün xüsusi model |
| Fastel LLM 2.3 Lite | 1.02 GB | 4 GB+ RAM | Bizim opsional 1B modelimiz |

Qeyd: Edge0-8B model faylı 4.5 GiB (ikilik) ≈ 4.82 GB (onluq) ölçüdədir.
Bütün modellər Hugging Face-dən (Fastel LLM 2.3 Lite isə GitHub Release-dən)
yüklənir; linklər kartdakı repo adı əsasında mövcuddur.

Tövsiyə cihaza görə dəyişir: Android telefonlarda 12 GB+ RAM olmadıqca
4B modellər üstün tutulur; Windows-da 12 GB+ RAM və 20 GB+ boş yer varsa
Qwen3-30B-A3B, 8 GB+ RAM varsa Edge0-8B-A1B, 6 GB+ varsa Qwen3-4B,
əks halda Gemma 3 4B təklif olunur.

Sistem cihazınızın RAM-ına və boş yaddaşına baxıb hansı modelin rahat,
hansının yavaş və ya uyğunsuz olduğunu göstərir.

- Modeli açmaq üçün **“Aç və söhbətə başla”** düyməsini basın.
- İlk yüklənmə 30–60 saniyə çəkə bilər, sonra söhbət sürətli olur.
- Model faylı yoxdursa, **“Yüklə”** düyməsi ilə endirilir (internet lazımdır).

## 3. Söhbət

- Aşağıdakı yazı sahəsinə mesajınızı yazıb **Enter** və ya ağ düymə ilə göndərin.
- Cavabı dayandırmaq üçün qırmızı **Dayandır** düyməsini (tooltip: Stop) basın.
- Yeni söhbət üçün yuxarısındakı **＋** (yeni söhbət) ikonunu basın.
- Modeli dəyişmək üçün yuxarı soldakı model adına klikləyin.

## 3.1. Agent rejimi (lokal alətlər)

Söhbət ekranının yuxarısındakı **Agent** düyməsini basmaqla lokal agent rejimini açın.
Bu rejimdə model bu alətlərdən istifadə edə bilər:

- **system_info** — əməliyyat sistemi, CPU, vaxt məlumatı
- **list_dir** — ev qovluğundakı faylların siyahısı
- **read_file** — mətn faylını oxumaq (2 MB-a qədər)
- **write_file** — təhlükəsiz sandbox qovluğuna fayl yazmaq
  (`C:\Users\<istifadəçi>\AppData\Roaming\Fastel\agent_files`)
- **run_python** — Python kodunu agent qovluğunda işlətmək (20 saniyə limit).
  Qeyd: bu, əməliyyat sistemi səviyyəsində sandbox deyil; kod istifadəçinin
  icazələri çərçivəsində fayllara çıxış əldə edə bilər.

Nümunə: Agent rejimi aktiv ikən yazın: *“Sistem məlumatını göstər”* və ya
*“Ev qovluğumdakı faylları göstər”*. Model aləti JSON şəklində çağırır,
tətbiq onu icra edib nəticəni modelə qaytarır.

## 3.2. Söhbət tarixçəsi

Yazdığınız bütün söhbətlər avtomatik olaraq `%APPDATA%\Fastel\chats\conversations.json`
faylında saxlanılır. Desktop pəncərədə sol paneldə **“SON SÖHBƏTLƏR”** siyahısından
əvvəlki söhbətləri aça, silə və ya **“Yeni söhbət”** düyməsi ilə təmiz söhbətə
başlaya bilərsiniz. Söhbəti açanda onun modeli hələ yüklü deyilsə, tətbiq həmin
modeli avtomatik yükləyir.

## 4. Benchmark

**Benchmark** bölməsində açıq modelin sürətini ölçə bilərsiniz. Tətbiq GPU
(Vulkan) varsa onu avtomatik istifadə edir: RTX 4060 8 GB ilə Gemma 3 4B ~48
tok/s, Edge0-8B ~35–40 tok/s (2 GB RAM limiti ilə). GPU olmayan cihazlarda CPU
ilə işləyir. İlk GPU cavabı şader kompilyasiyası səbəbindən gec ola bilər.
Nəticələr:
saniyədə token (tok/s), ilk token gecikməsi (ms), prefill sürəti, pik RAM
və tətbiq olunan RAM limiti. Ölçmələr cihazda saxlanılır.

## 5. Ayarlar

- **RAM limiti:** Avtomatik, 1.5 GB, 2 GB, 3 GB və ya Limitsiz.
  Az RAM üçün “Avtomatik” tövsiyə olunur; “Limitsiz” daha sürətlidir, amma
  daha çox RAM istifadə edir.
- **Kontekst pəncərəsi:** modelin yadda saxladığı söhbət uzunluğu.
- **Yaradıcılıq (temperature):** aşağı = dəqiq, yuxarı = yaradıcı.
- **Modellər qovluğu:** GGUF fayllarının saxlandığı yer.

## 6. Fayllar harada saxlanılır?

Windows-da:

```
C:\Users\<istifadəçi>\AppData\Roaming\Fastel\
  models\          <- GGUF model faylları
  settings.json    <- ayarlar
  benchmarks.json  <- benchmark tarixçəsi
```

Başqa GGUF faylını `models` qovluğuna atsanız, tətbiq avtomatik görəcək.

## 7. Tez-tez verilən suallar

**İnternet lazımdırmı?** Yox. Yalnız ilk dəfə model yükləmək üçün lazımdır.

**4 GB RAM-lı telefonda 8B işləyərmi?** Texniki olaraq mümkündür, amma yavaş
olur. Belə cihazlar üçün **Gemma 3 4B** tövsiyə olunur.

**Mesajlarım haraya gedir?** Heç yere. Hamısı cihazınızda emal olunur.
