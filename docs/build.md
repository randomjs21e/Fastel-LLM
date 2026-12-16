# Build guide

## Prerequisites

| Tool | Version | Notes |
|---|---|---|
| Flutter | 3.50+ stable | `flutter doctor` must pass |
| JDK | 17 | Temurin recommended |
| Android SDK | API 35+ | `ANDROID_HOME` set |
| Android NDK | 28.x | for the engine |
| CMake | 3.22+ | bundled with the Android SDK is fine |
| Ninja | 1.11+ | Android builds |
| Visual Studio 2022 | C++ workload | Windows desktop only |
| Xcode | 16+ | macOS desktop only |

## Android

```bash
export ANDROID_HOME=$HOME/Android/Sdk
export ANDROID_NDK=$ANDROID_HOME/ndk/28.2.13676358

cd app
flutter pub get
flutter run -d <device>
```

The engine is built by Gradle via `externalNativeBuild` (see
`engine/CMakeLists.txt`), producing `libfastelcore.so` for `arm64-v8a`
and `x86_64` (emulator).

For a release APK:

```bash
flutter build apk --release --target-platform android-arm64
```

16 KB page-size devices (Android 15+) are supported; the engine is linked with
`-Wl,-z,max-page-size=16384`.

## Windows

```powershell
cd app
flutter pub get
flutter run -d windows
```

The engine is built with CMake (MSVC) and copied next to `app.exe` by the
`fastel_core` FFI plugin.

## Linux

```bash
sudo apt install cmake ninja-build libgtk-3-dev
flutter run -d linux
```

## macOS

```bash
flutter run -d macos
```

Metal backend is enabled automatically when available.

## Engine-only build (for tests / benchmarks)

```bash
cmake -B engine/build -S engine -DCMAKE_BUILD_TYPE=Release -DFASTEL_BUILD_TESTS=ON
cmake --build engine/build -j
./engine/build/fastel_cli -m /path/to/model.gguf -p "Salam!"
```

## CI

GitHub Actions matrix:

* `ubuntu-latest` — engine + Linux app build
* `windows-latest` — engine + Windows app build
* `macos-latest` — engine + macOS app build
* `ubuntu-latest` + Android SDK — APK

Workflow files live in `.github/workflows/`.
