# Mobil (PocketPal) benchmark — status (17 dek 2026, 21:33)

- PocketPal v1.25.1 APK yüklənib: D:\exp\mobile\work\pocketpal-v1.25.1.apk (304.9 MB)
  (GitHub a-ghorbani/pocketpal-ai, release v1.25.1).
- Emulyator: Android SDK 37.1.11, AVD Pixel_9a (x86_64, android-37.1, 4 GB RAM).
  WHPX aktivdir, amma emulyator 3 cəhddə də host ANGLE/D3D11 assert
  (StateManager11.cpp:1197 syncState, mVertexArray11) ilə çökdü:
  1) -gpu swiftshader_indirect    -> crash
  2) -gpu guest (lavapipe fallback) -> crash
  3) -gpu swiftshader_indirect -feature -Vulkan -> proses erkən çıxdı
  Loglar: D:\exp\mobile\work\emulator*.log
- Real telefon qoşulu deyil (adb devices boş).
- Nəticə: PocketPal vs Fastel mobil tok/s rəqəmləri BU GÜN ÖLÇÜLMƏDİ.
  Uydurma rəqəm verilmir. Ölçmə üçün ya işlək emulyator/telefon, ya da
  PocketPal-ın llama.rn (llama.cpp b12292) mühərriki ilə real cihaz testi lazımdır.
