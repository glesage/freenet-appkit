package org.freenet.appkit

import android.annotation.SuppressLint
import android.net.Uri
import android.webkit.WebView
import androidx.webkit.JavaScriptReplyProxy
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import org.freenet.mobile.WebBridge
import org.freenet.mobile.bridgeScript

/**
 * Carries bridge messages between a page and [WebBridge]. The page sends text
 * through `window.freenetHostPort.postMessage`, and replies and events come
 * back through the same object's `onmessage`.
 */
class WebBridgeHost(val bridge: WebBridge) {
    companion object {
        const val PORT_NAME = "freenetHostPort"
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var reply: JavaScriptReplyProxy? = null

    /**
     * Install the bridge on [webView] for the main frame of pages from
     * [origin], as `BundleServer.start` returned it.
     */
    @SuppressLint("RequiresFeature")
    fun install(webView: WebView, origin: String) {
        require(WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)) {
            "this WebView cannot carry bridge messages"
        }
        WebViewCompat.addWebMessageListener(webView, PORT_NAME, setOf(origin)) { _, message, _, isMainFrame, proxy ->
            if (!isMainFrame) return@addWebMessageListener
            reply = proxy
            val text = message.data ?: return@addWebMessageListener
            scope.launch {
                val answer = bridge.handle(text)
                proxy.postMessage(answer)
            }
        }
        if (WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
            WebViewCompat.addDocumentStartJavaScript(webView, bridgeScript(), setOf(origin))
        }
    }

    /** Send an event to the page, once it has sent its first message. */
    fun deliver(json: String) {
        scope.launch { reply?.postMessage(json) }
    }

    fun close() {
        reply = null
    }
}

/** The origin of an http URL, such as `http://127.0.0.1:7509`. */
fun originOf(url: String): String {
    val uri = Uri.parse(url)
    val port = if (uri.port > 0) ":${uri.port}" else ""
    return "${uri.scheme}://${uri.host}$port"
}
