Fastel LLM v0.3.0 - Windows portativ versiya
==========================================

NECƏ İŞƏ SALMAQ:
1. "FastelLLM.exe" faylına iki dəfə klikləyin.
2. İlk açılışda cihazınız (RAM, boş yaddaş, prosessor) yoxlanılır və sizə
   uyğun model tövsiyə olunur.
3. "Modellər" bölməsində modeli açın və ya yükləyin.
4. "Söhbət" bölməsində mesaj yazıb göndərin.

MODEL SEÇİMİ:
- Kiçik: Gemma 3 4B (~2.5 GB) - 4 GB RAM-lı telefonlar / zəif kompüterlər
- Orta:  Edge0-8B-A1B (~4.8 GB) - 8 GB+ RAM-lı telefonlar / 16 GB noutbuklar
- Böyük: Edge0-35B-A3B (~23 GB) - 12+ GB RAM, ~25 GB boş yer (hazırlanır)

SÜRƏT:
Vulkan dəstəkli build daxildir. Kompüterdə ayrıca GPU (məsələn, NVIDIA RTX)
varsa, tətbiq onu avtomatik seçir: Gemma 3 4B ~48 tok/s, Edge0-8B ~35-40 tok/s
(RTX 4060 8 GB, 2 GB RAM limiti ilə). GPU yoxdursa, CPU ilə işləyir.
İlk açılışda GPU şaderləri hazırlanarkən ilk cavab 20-60 saniyə çəkə bilər.

Bütün modellər offline işləyir. İnternet yalnız model yükləmək üçün lazımdır.
Model faylları: C:\Users\<istifadəçi>\AppData\Roaming\Fastel\models

AGENT REJIMI:
Söhbət ekranının yuxarısındakı "Agent" düyməsini basın. Bu rejimdə model
sistem məlumatını oxuya, ev qovluğundakı faylları göstərə, fayl oxuya/yaza
(yazma qovluğu: %APPDATA%\Fastel\agent_files) və Python kodu işlədə bilər.
Qeyd: run_python əməliyyat sistemi sandbox-u deyil (20 saniyə limit).
Nümunə: "Sistem məlumatını göstər" və ya "Ev qovluğumdakı faylları göstər".

BENCHMARK:
"Benchmark" bölməsində açıq modelin sürətini (tok/s), ilk token gecikməsini,
pik RAM-ı ölçə bilərsiniz. Ətraflı nəticələr: docs\benchmarks\REPORT.md

ƏTRAFLI TƏLİMAT: QULLANMA.md
