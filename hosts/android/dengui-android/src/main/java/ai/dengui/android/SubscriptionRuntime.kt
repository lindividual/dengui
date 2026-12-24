package ai.dengui.android

import android.content.Context
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.util.concurrent.ConcurrentHashMap

private val jsonNumberRegex = Regex("^-?(?:0|[1-9]\\d*)(?:\\.\\d+)?(?:[eE][+-]?\\d+)?$")

internal fun parseWebSocketText(text: String): Any {
  val trimmed = text.trim()
  if (trimmed.isEmpty()) {
    return JSONObject().put("type", "text").put("body", text)
  }
  val parsed: Any? = try {
    when {
      trimmed.startsWith("{") || trimmed.startsWith("[") || trimmed.startsWith("\"") -> {
        val tokener = JSONTokener(trimmed)
        val value = tokener.nextValue()
        var hasTrailing = false
        while (tokener.more()) {
          val ch = tokener.next()
          if (ch != '\u0000' && !ch.isWhitespace()) {
            hasTrailing = true
            break
          }
        }
        if (hasTrailing) null else value
      }
      trimmed == "true" -> true
      trimmed == "false" -> false
      trimmed == "null" -> JSONObject.NULL
      jsonNumberRegex.matches(trimmed) -> {
        val tokener = JSONTokener(trimmed)
        val value = tokener.nextValue()
        if (tokener.more()) null else value
      }
      else -> null
    }
  } catch (_: Throwable) {
    null
  }
  return parsed ?: JSONObject().put("type", "text").put("body", text)
}

class SubscriptionRuntime private constructor(
  private val context: Context?,
  client: Lazy<OkHttpClient>,
) {
  @JvmOverloads
  constructor(context: Context? = null, httpClient: OkHttpClient? = null) : this(context, lazy {
    httpClient ?: OkHttpClient.Builder().cookieJar(InMemoryCookieJar()).build()
  })

  constructor(context: Context, effectRuntime: EffectRuntime) :
    this(context, lazy { effectRuntime.httpClient })

  private val httpClient by client
  private class Entry(
    val cancel: () -> Unit,
    val send: ((Any?) -> JSONObject)? = null,
  )

  private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
  private val entries = ConcurrentHashMap<String, Entry>()

  fun apply(ops: JSONArray, emit: (Int, Any) -> Unit) {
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

  private fun start(op: JSONObject, emit: (Int, Any) -> Unit) {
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
        val monitor = DefaultNetworkMonitor(context) { online ->
          emit(id, JSONObject().put("online", online))
        }
        // A synchronous initial event may immediately stop or replace us.
        entries[key] = Entry(cancel = monitor::stop)
        monitor.start()
        return
      }

      "ws" -> {
        val url = payload.optString("url", "")
        if (url.isEmpty()) {
          emit(id, JSONObject().put("type", "error").put("error", "invalid ws url"))
          return
        }
        val request = try {
          val reqBuilder = Request.Builder().url(url)
          val headers = payload.optJSONObject("headers")
          if (headers != null) {
            val keys = headers.keys()
            while (keys.hasNext()) {
              val k = keys.next()
              reqBuilder.addHeader(k, headers.optString(k, ""))
            }
          }
          reqBuilder.build()
        } catch (_: IllegalArgumentException) {
          emit(id, JSONObject().put("type", "error").put("error", "invalid ws request"))
          return
        }
        val ws = httpClient.newWebSocket(
          request,
          object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
              emit(id, JSONObject().put("type", "open"))
            }

            override fun onMessage(webSocket: WebSocket, text: String) {
              emit(id, parseWebSocketText(text))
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

      DengCapabilityKinds.HTTP_STREAM -> {
        val url = payload.optString("url", "")
        if (url.isEmpty()) {
          emit(
            id,
            JSONObject().put("ok", false).put(
              "error",
              JSONObject()
                .put("code", "invalid_input")
                .put("message", "invalid http.stream url")
                .put("retryable", false),
            ),
          )
          return
        }
        val method = payload.optString("method", "GET").uppercase()
        val request = try {
          val reqBuilder = Request.Builder().url(url).header("Accept", "text/event-stream")
          val headers = payload.optJSONObject("headers")
          if (headers != null) {
            val keys = headers.keys()
            while (keys.hasNext()) {
              val k = keys.next()
              reqBuilder.header(k, headers.optString(k, ""))
            }
          }
          if (method != "GET" && method != "HEAD") {
            val bodyStr = payload.optString("body", "")
            val mediaType = headers?.optString("Content-Type", "application/json") ?: "application/json"
            val reqBody = bodyStr.toRequestBody(mediaType.toMediaType())
            reqBuilder.method(method, reqBody)
          } else {
            reqBuilder.method(method, null)
          }
          reqBuilder.build()
        } catch (e: IllegalArgumentException) {
          emit(
            id,
            JSONObject().put("ok", false).put(
              "error",
              JSONObject()
                .put("code", "invalid_input")
                .put("message", e.message ?: "invalid http.stream request")
                .put("retryable", false),
            ),
          )
          return
        }
        val call = httpClient.newCall(request)
        val job: Job = scope.launch {
          try {
            call.execute().use { resp ->
              if (!resp.isSuccessful) {
                val retryable = resp.code >= 500 || resp.code == 429
                emit(
                  id,
                  JSONObject().put("ok", false).put(
                    "error",
                    JSONObject()
                      .put("code", "io_error")
                      .put("message", "http.stream status ${resp.code}")
                      .put("retryable", retryable),
                  ),
                )
                return@launch
              }
              val body = resp.body ?: run {
                emit(id, JSONObject().put("ok", true).put("value", JSONObject().put("done", true)))
                return@launch
              }
              var currentEvent = "message"
              var currentId: String? = null
              val dataLines = mutableListOf<String>()
              fun flushEvent() {
                if (dataLines.isEmpty()) return
                val value = JSONObject()
                  .put("event", currentEvent)
                  .put("data", dataLines.joinToString("\n"))
                if (currentId != null) value.put("id", currentId)
                emit(id, JSONObject().put("ok", true).put("value", value))
                currentEvent = "message"
                currentId = null
                dataLines.clear()
              }
              body.source().use { source ->
                while (isActive) {
                  val line = source.readUtf8Line() ?: break
                  when {
                    line.isEmpty() -> flushEvent()
                    line.startsWith(":") -> continue
                    line.startsWith("event:") -> currentEvent = line.substring(6).trim()
                    line.startsWith("data:") -> {
                      val raw = line.substring(5)
                      dataLines.add(if (raw.startsWith(" ")) raw.substring(1) else raw)
                    }
                    line.startsWith("id:") -> currentId = line.substring(3).trim()
                  }
                }
              }
              if (isActive) {
                flushEvent()
                emit(id, JSONObject().put("ok", true).put("value", JSONObject().put("done", true)))
              }
            }
          } catch (e: java.io.InterruptedIOException) {
            if (isActive) {
              emit(
                id,
                JSONObject().put("ok", false).put(
                  "error",
                  JSONObject()
                    .put("code", "timeout")
                    .put("message", e.message ?: "stream timed out")
                    .put("retryable", true),
                ),
              )
            }
          } catch (e: Throwable) {
            if (isActive && !call.isCanceled()) {
              emit(
                id,
                JSONObject().put("ok", false).put(
                  "error",
                  JSONObject()
                    .put("code", "io_error")
                    .put("message", e.message ?: "http.stream error")
                    .put("retryable", true),
                ),
              )
            }
          }
        }
        Entry(
          cancel = {
            call.cancel()
            job.cancel()
          },
        )
      }

      else -> Entry(cancel = {})
    }
    entries[key] = entry
  }
}
