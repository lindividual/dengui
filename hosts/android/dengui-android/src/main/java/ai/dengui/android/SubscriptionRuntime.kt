package ai.dengui.android

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.ConcurrentHashMap

class SubscriptionRuntime(
  private val context: Context? = null,
  private val httpClient: OkHttpClient = OkHttpClient.Builder()
    .cookieJar(InMemoryCookieJar())
    .build(),
) {
  constructor(context: Context, effectRuntime: EffectRuntime) : this(context, effectRuntime.httpClient)
  private class Entry(
    val cancel: () -> Unit,
    val send: ((Any?) -> JSONObject)? = null,
  )

  private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
  private val entries = ConcurrentHashMap<String, Entry>()

  fun apply(ops: JSONArray, emit: (Int, JSONObject) -> Unit) {
    for (i in 0 until ops.length()) {
      val op = ops.optJSONObject(i) ?: continue
      val opType = op.optString("op", "")
      val key = op.optString("key", "")
      if (opType == "stop") {
        stop(key)
      } else if (opType == "start") {
        stop(key)
        start(op, emit)
      }
    }
  }

  fun send(key: String, message: Any?): JSONObject {
    val entry = entries[key]
      ?: return JSONObject().put("ok", false).put("error", "subscription not active: $key")
    val sender = entry.send
      ?: return JSONObject().put("ok", false).put("error", "subscription does not accept send: $key")
    return sender(message)
  }

  fun stopAll() {
    entries.keys.toList().forEach { stop(it) }
    scope.cancel()
  }

  private fun stop(key: String) {
    entries.remove(key)?.cancel?.invoke()
  }

  private fun start(op: JSONObject, emit: (Int, JSONObject) -> Unit) {
    val id = op.optInt("id", -1)
    val key = op.optString("key", "")
    val kind = op.optString("kind", "")
    val payload = op.optJSONObject("payload") ?: JSONObject()

    val entry: Entry = when (kind) {
      "interval" -> {
        val ms = payload.optLong("ms", 1000L).coerceAtLeast(10L)
        val job: Job = scope.launch {
          var tick = 0
          while (isActive) {
            delay(ms)
            tick += 1
            emit(id, JSONObject().put("tick", tick))
          }
        }
        Entry(cancel = { job.cancel() })
      }

      "network" -> {
        val cm = context?.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        if (cm == null) {
          emit(id, JSONObject().put("online", true))
          Entry(cancel = {})
        } else {
          val activeCaps = cm.getNetworkCapabilities(cm.activeNetwork)
          val initialOnline = activeCaps?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true
          emit(id, JSONObject().put("online", initialOnline))
          val cb = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
              emit(id, JSONObject().put("online", true))
            }

            override fun onLost(network: Network) {
              emit(id, JSONObject().put("online", false))
            }
          }
          cm.registerDefaultNetworkCallback(cb)
          Entry(cancel = { runCatching { cm.unregisterNetworkCallback(cb) } })
        }
      }

      "ws" -> {
        val url = payload.optString("url", "")
        if (url.isEmpty()) {
          emit(id, JSONObject().put("type", "error").put("error", "invalid ws url"))
          return
        }
        val reqBuilder = Request.Builder().url(url)
        val headers = payload.optJSONObject("headers")
        if (headers != null) {
          val keys = headers.keys()
          while (keys.hasNext()) {
            val k = keys.next()
            reqBuilder.addHeader(k, headers.optString(k, ""))
          }
        }
        val ws = httpClient.newWebSocket(
          reqBuilder.build(),
          object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
              emit(id, JSONObject().put("type", "open"))
            }

            override fun onMessage(webSocket: WebSocket, text: String) {
              val parsed = try {
                JSONObject(text)
              } catch (_: Throwable) {
                JSONObject().put("type", "text").put("body", text)
              }
              emit(id, parsed)
            }

            override fun onClosed(webSocket: WebSocket, code: Int, reason: String) {
              emit(id, JSONObject().put("type", "close").put("code", code).put("reason", reason))
            }

            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
              emit(id, JSONObject().put("type", "error").put("error", t.message ?: "ws error"))
            }
          },
        )
        Entry(
          cancel = { ws.close(1000, null) },
          send = { msg ->
            val text = when (msg) {
              is String -> msg
              else -> msg?.toString() ?: "{}"
            }
            JSONObject().put("ok", ws.send(text))
          },
        )
      }

      else -> Entry(cancel = {})
    }
    entries[key] = entry
  }
}
