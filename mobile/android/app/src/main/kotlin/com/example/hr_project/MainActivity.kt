package com.example.hr_project

import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.pdf.PdfRenderer
import android.os.Build
import android.os.ParcelFileDescriptor
import java.io.File
import android.speech.tts.TextToSpeech
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "interview/pdf")
            .setMethodCallHandler { call, result ->
                val bytes = call.arguments as? ByteArray
                if (call.method != "extract" || bytes == null || bytes.size > 5242880 || Build.VERSION.SDK_INT < 35) {
                    result.error("UNSUPPORTED", "Use a text resume", null)
                } else {
                    Thread {
                        val text = runCatching { extractText(bytes) }.getOrNull()
                        runOnUiThread { result.success(text) }
                    }.start()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "interview/voices")
            .setMethodCallHandler { call, result ->
                if (call.method != "install") {
                    result.notImplemented()
                } else {
                    try {
                        startActivity(Intent(TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA))
                        result.success(true)
                    } catch (_: ActivityNotFoundException) {
                        result.success(false)
                    }
                }
            }
    }

    @android.annotation.TargetApi(35)
    private fun extractText(bytes: ByteArray): String {
        val file = File.createTempFile("resume", ".pdf", cacheDir)
        try {
            file.writeBytes(bytes)
            ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
                // Remove the directory entry while the renderer still holds the descriptor.
                file.delete()
                PdfRenderer(fd).use { pdf ->
                    require(pdf.pageCount in 1..20)
                    val text = StringBuilder()
                    for (index in 0 until pdf.pageCount) {
                        pdf.openPage(index).use { page ->
                            for (item in page.textContents) {
                                text.appendLine(item.text)
                                if (text.length > 8000) return text.take(8001).toString()
                            }
                        }
                    }
                    return text.toString()
                }
            }
        } finally {
            file.delete()
        }
    }
}
