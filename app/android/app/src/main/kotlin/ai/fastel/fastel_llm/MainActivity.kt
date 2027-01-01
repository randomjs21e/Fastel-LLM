package ai.fastel.fastel_llm

import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "ai.fastel/system"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "appSupportDir" -> result.success(filesDir.absolutePath)

                    "nativeLibraryDir" ->
                        result.success(applicationInfo.nativeLibraryDir)

                    "startDownloadService" -> {
                        val intent = Intent(this, DownloadService::class.java)
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(intent)
                        } else {
                            startService(intent)
                        }
                        result.success(true)
                    }

                    "stopDownloadService" -> {
                        stopService(Intent(this, DownloadService::class.java))
                        result.success(true)
                    }

                    "shareText" -> {
                        val text = call.argument<String>("text") ?: ""
                        val subject = call.argument<String>("subject") ?: "Fastel LLM"
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_SUBJECT, subject)
                            putExtra(Intent.EXTRA_TEXT, text)
                        }
                        val chooser = Intent.createChooser(send, subject)
                        startActivity(chooser)
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }
    }
}