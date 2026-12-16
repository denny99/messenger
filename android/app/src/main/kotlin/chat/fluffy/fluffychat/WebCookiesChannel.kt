package chat.fluffy.fluffychat

import android.content.Context
import android.webkit.CookieManager
import android.webkit.WebStorage
import android.webkit.WebView
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Cookies der Webansicht für die Anmeldung bei Google Chat und Discord
 * (lib/networks/web_cookies.dart). Android nennt Cookies nur je Adresse und
 * ohne Domain und Pfad, deshalb gibt Dart die Adresse mit.
 */
object WebCookiesChannel {
    private const val NAME = "com.deltastone.chat/web_cookies"

    fun register(messenger: BinaryMessenger, context: Context) {
        MethodChannel(messenger, NAME).setMethodCallHandler { call, result ->
            when (call.method) {
                "getAll" -> result.success(cookies(call.arguments as? String))
                "clear" -> {
                    WebStorage.getInstance().deleteAllData()
                    WebView(context).apply {
                        clearCache(true)
                        destroy()
                    }
                    val cookies = CookieManager.getInstance()
                    cookies.removeAllCookies {
                        cookies.flush()
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun cookies(url: String?): List<Map<String, String>> {
        val host = url?.let { android.net.Uri.parse(it).host } ?: return emptyList()
        val header = CookieManager.getInstance().getCookie(url) ?: return emptyList()
        return header.split(";").mapNotNull { part ->
            val separator = part.indexOf('=')
            if (separator <= 0) return@mapNotNull null
            mapOf(
                "name" to part.substring(0, separator).trim(),
                "value" to part.substring(separator + 1).trim(),
                "domain" to host,
                "path" to "/",
            )
        }
    }
}
