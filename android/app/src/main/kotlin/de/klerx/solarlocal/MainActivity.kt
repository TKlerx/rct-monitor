package de.klerx.solarlocal

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.net.Inet4Address

class MainActivity : FlutterActivity() {
    private var documentResult: MethodChannel.Result? = null
    private var documentText: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rct_monitor/privacy")
            .setMethodCallHandler { call, result ->
                if (call.method != "openPrivacyPolicy") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val policy = Uri.parse("https://github.com/TKlerx/solar-local/blob/dev/PRIVACY.md")
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, policy))
                    result.success(true)
                } catch (_: ActivityNotFoundException) {
                    result.success(false)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rct_monitor/lan")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "localAddress" -> result.success(localAddress())
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rct_monitor/documents")
            .setMethodCallHandler { call, result ->
                if (documentResult != null) {
                    result.error("busy", "A document picker is already open", null)
                    return@setMethodCallHandler
                }
                val intent = when (call.method) {
                    "save" -> Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        type = call.argument<String>("mime") ?: "application/json"
                        putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                    }
                    "open" -> Intent(Intent.ACTION_OPEN_DOCUMENT).apply { type = "application/json" }
                    else -> {
                        result.notImplemented()
                        return@setMethodCallHandler
                    }
                }
                documentText = call.argument("contents")
                documentResult = result
                try {
                    startActivityForResult(intent.addCategory(Intent.CATEGORY_OPENABLE), 7049)
                } catch (error: Exception) {
                    documentResult = null
                    documentText = null
                    result.error("picker", error.message, null)
                }
            }
    }

    @Deprecated("Activity result callback for FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 7049) return
        val result = documentResult ?: return
        val text = documentText
        documentResult = null
        documentText = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        Thread {
            try {
                val response = if (text == null) {
                    val stream = contentResolver.openInputStream(uri) ?: error("Cannot open document")
                    stream.bufferedReader(Charsets.UTF_8).use { it.readText() }
                } else {
                    val stream = contentResolver.openOutputStream(uri, "wt") ?: error("Cannot write document")
                    stream.bufferedWriter(Charsets.UTF_8).use { it.write(text) }
                    "saved"
                }
                runOnUiThread { result.success(response) }
            } catch (error: Exception) {
                runOnUiThread { result.error("document", error.message, null) }
            }
        }.start()
    }

    private fun localAddress(): String? {
        val connectivity = getSystemService(ConnectivityManager::class.java) ?: return null
        val network = connectivity.activeNetwork ?: return null
        val capabilities = connectivity.getNetworkCapabilities(network) ?: return null
        if (capabilities.hasTransport(NetworkCapabilities.TRANSPORT_VPN) ||
            (!capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) &&
                !capabilities.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET))) return null

        return connectivity.getLinkProperties(network)?.linkAddresses
            ?.firstOrNull { it.address is Inet4Address && it.prefixLength == 24 }
            ?.address?.hostAddress
    }
}
