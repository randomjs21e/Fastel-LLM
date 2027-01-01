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

        ndk {
            // 32-bit ARM is below the memory floor for any useful model.
            // x86_64 is kept so the prototype also runs on the Pixel_9a
            // (API 37, 16 KB pages) emulator during development.
            abiFilters.clear()
            abiFilters += listOf("arm64-v8a", "x86_64")
        }
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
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
