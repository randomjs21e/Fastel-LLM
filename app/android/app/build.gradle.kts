plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "ai.fastel.fastel_llm"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    // FastelCore is built straight from the repository engine directory, so the
    // APK and the desktop binaries share one CMake definition.
    externalNativeBuild {
        cmake {
            path = file("../../../engine/CMakeLists.txt")
        }
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "ai.fastel.fastel_llm"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        externalNativeBuild {
            cmake {
                val fastelArgs = mutableListOf(
                    "-DFASTEL_BUILD_CLI=OFF",
                    "-DFASTEL_BUILD_SHARED=ON",
                    "-DCMAKE_BUILD_TYPE=Release",
                )
                if (System.getenv("FASTEL_ANDROID_VULKAN") == "ON") {
                    fastelArgs += "-DFASTEL_LLAMA_VULKAN=ON"
                    val sdk = System.getenv("VULKAN_SDK") ?: "D:/VulkanSDK/1.4.363.0"
                    fastelArgs += "-DSPIRV-Headers_DIR=$sdk/Lib/cmake/SPIRV-Headers"
                    fastelArgs += "-DVulkan_GLSLC_EXECUTABLE=$sdk/Bin/glslc.exe"
                }
                arguments += fastelArgs
                cppFlags += listOf("-std=c++17", "-fexceptions", "-frtti")
            }
        }

        // NOTE: no unconditional `ndk.abiFilters` — AGP rejects it together
        // with `--split-per-abi`. Build per-ABI split APKs with:
        //   flutter build apk --release --split-per-abi \
        //     --target-platform android-arm64,android-x64
        // For a single universal APK (arm64-v8a + x86_64) set
        // FASTEL_ANDROID_ABI_FILTER=1 in the environment and build WITHOUT
        // --split-per-abi (the filter then keeps armeabi-v7a out; 32-bit ARM
        // has no jniLibs and is below the memory floor for useful models).
        if (System.getenv("FASTEL_ANDROID_ABI_FILTER") == "1") {
            ndk {
                abiFilters.clear()
                abiFilters += listOf("arm64-v8a", "x86_64")
            }
        }
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    // Fastel Server on Android runs the bundled llama-server binary from
    // jniLibs (libfastel_llama_server.so + llama.cpp libs). Legacy packaging
    // extracts native libs into nativeLibraryDir so the executable can be run.
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
