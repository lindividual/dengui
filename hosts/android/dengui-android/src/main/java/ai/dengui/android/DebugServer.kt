package ai.dengui.android

import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.Executors
import kotlin.concurrent.thread

object DebugServer {
  private val pool = Executors.newCachedThreadPool()

  fun startIfEnabled(enabled: Boolean, port: Int = 9229, handler: (String) -> String) {
    if (!enabled || port <= 0 || port >= 65536) return
    thread(isDaemon = true, name = "dengui-debug-accept") {
      runCatching {
        val server = ServerSocket(port, 16, InetAddress.getByName("127.0.0.1"))
        server.reuseAddress = true
        while (!server.isClosed) {
          val client = server.accept()
          pool.execute { handleClient(client, handler) }
        }
      }
    }
  }

  private fun handleClient(client: Socket, handler: (String) -> String) {
    client.use { sock ->
      val reader = BufferedReader(InputStreamReader(sock.getInputStream(), Charsets.UTF_8))
      val writer = OutputStreamWriter(sock.getOutputStream(), Charsets.UTF_8)
      while (true) {
        val line = reader.readLine() ?: break
        val resp = execute(line, handler)
        writer.write(resp + "\n")
        writer.flush()
      }
    }
  }

  private fun execute(line: String, handler: (String) -> String): String {
    val req = try {
      JSONObject(line)
    } catch (_: Throwable) {
      return handler(line)
    }
    val cmd = req.optString("cmd", "")
    if (cmd != "wait_for" && cmd != "wait_settle") {
      return handler(line)
    }

    val timeoutMs = req.optLong("timeout_ms", 5000L).coerceIn(0L, 120_000L)
    val intervalMs = req.optLong("interval_ms", 20L).coerceIn(1L, 1000L)
    val startMs = System.currentTimeMillis()
    var lastResp = ""
    while (true) {
      lastResp = handler(line)
      val obj = try {
        JSONObject(lastResp)
      } catch (_: Throwable) {
        null
      }
      if (obj != null) {
        if (obj.has("ok") && !obj.optBoolean("ok", true)) {
          return lastResp
        }
        val matched = obj.optBoolean("matched", false)
        val settled = obj.optBoolean("settled", false)
        if ((cmd == "wait_for" && matched) || (cmd == "wait_settle" && settled)) {
          return lastResp
        }
      }
      val elapsed = System.currentTimeMillis() - startMs
      if (elapsed >= timeoutMs) {
        if (obj != null) {
          obj.put("timeout", true)
          obj.put("elapsed_ms", elapsed)
          return obj.toString()
        }
        return lastResp
      }
      Thread.sleep(intervalMs)
    }
  }
}
