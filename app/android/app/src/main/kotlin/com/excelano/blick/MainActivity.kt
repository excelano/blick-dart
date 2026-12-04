// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

package com.excelano.blick

import android.content.ActivityNotFoundException
import android.content.Intent
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var pendingSave: Pair<ByteArray, MethodChannel.Result>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.excelano.blick/files")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "open" -> open(File(call.argument<String>("path")!!), result)
                    "save" -> save(call.argument<String>("name")!!, call.argument<ByteArray>("bytes")!!, result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun open(file: File, result: MethodChannel.Result) {
        val uri = FileProvider.getUriForFile(this, "$packageName.files", file)
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, mimeTypeOf(file.name))
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        try {
            startActivity(intent)
            result.success(true)
        } catch (_: ActivityNotFoundException) {
            result.success(false)
        }
    }

    private fun save(name: String, bytes: ByteArray, result: MethodChannel.Result) {
        pendingSave?.second?.success(false)
        pendingSave = bytes to result
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(mimeTypeOf(name))
            .putExtra(Intent.EXTRA_TITLE, name)
        startActivityForResult(intent, SAVE_REQUEST)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SAVE_REQUEST) return super.onActivityResult(requestCode, resultCode, data)
        val (bytes, result) = pendingSave ?: return
        pendingSave = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) return result.success(false)
        try {
            contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: return result.error("save", "no stream for $uri", null)
            result.success(true)
        } catch (e: Exception) {
            result.error("save", e.message, null)
        }
    }

    private fun mimeTypeOf(name: String): String =
        MimeTypeMap.getSingleton().getMimeTypeFromExtension(name.substringAfterLast('.', "").lowercase())
            ?: "application/octet-stream"

    private companion object {
        const val SAVE_REQUEST = 0x626c
    }
}
