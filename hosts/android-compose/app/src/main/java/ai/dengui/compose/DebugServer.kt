package ai.dengui.compose

import android.util.Log
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.ServerSocket
import java.net.Socket
import kotlin.concurrent.thread
import org.json.JSONObject

/**
 * The Android debug transport: a line-based TCP server, the same protocol
 * as hosts/apple/DebugServer.swift. One JSON command per line in, one JSON
 * response per line out. Commands themselves are executed on the MoonBit
 * core thread (see DengCore.debugCommand) — this class owns only the
 * socket. Reach it from the host machine with `adb forward`.
 */
class DebugServer(
    private val port: Int,
    private val execute: (String) -> String,
    private val intercept: (String) -> String? = { null },
) {
    @Volatile private var running = true

    fun start() {
        thread(name = "dengui-debug-server", isDaemon = true) {
            try {
                val server = ServerSocket(port)
                Log.i("DebugServer", "listening on $port")
                while (running) {
                    val client = try { server.accept() } catch (e: Exception) { break }
                    thread(name = "dengui-debug-client", isDaemon = true) {
                        serve(client)
                    }
                }
            } catch (e: Exception) {
                Log.e("DebugServer", "server failed on $port", e)
            }
        }
    }

    /**
     * Match the Apple transport contract: `wait_for` and `wait_settle` are
     * bounded host-side polls. The MoonBit core itself stays synchronous and
     * single-threaded; this transport owns only the waiting loop.
     */
    private fun executeWithWait(line: String, execute: (String) -> String): String {
        val request = try { JSONObject(line) } catch (e: Exception) { return execute(line) }
        val cmd = request.optString("cmd")
        if (cmd != "wait_for" && cmd != "wait_settle") return execute(line)

        val timeoutMs = request.optDouble("timeout_ms", 5000.0).coerceIn(0.0, 120000.0)
        val intervalMs = request.optDouble("interval_ms", 20.0).coerceIn(1.0, 1000.0).toLong()
        val started = System.nanoTime()
        var lastResponse = ""
        var lastObject: JSONObject? = null

        while (true) {
            lastResponse = execute(line)
            lastObject = try { JSONObject(lastResponse) } catch (e: Exception) { null }
            lastObject?.let { obj ->
                if (!obj.optBoolean("ok", false)) return lastResponse
                val matched = obj.optBoolean("matched", false)
                val settled = obj.optBoolean("settled", false)
                if ((cmd == "wait_for" && matched) || (cmd == "wait_settle" && settled)) {
                    return lastResponse
                }
            }

            val elapsed = (System.nanoTime() - started) / 1_000_000.0
            if (elapsed >= timeoutMs) {
                lastObject?.let { obj ->
                    obj.put("timeout", true)
                    obj.put("elapsed_ms", elapsed)
                    return obj.toString()
                }
                return lastResponse
            }
            Thread.sleep(intervalMs)
        }
    }

    private fun serve(client: Socket) {
        try {
            client.use { sock ->
                val reader = BufferedReader(InputStreamReader(sock.getInputStream()))
                val writer = sock.getOutputStream().bufferedWriter()
                while (true) {
                    val line = reader.readLine() ?: break
                    if (line.isBlank()) continue
                    val effective = try { intercept(line) ?: line } catch (e: Exception) { line }
                    val response = try {
                        executeWithWait(effective, execute)
                    } catch (e: Exception) {
                        "{\"ok\":false,\"error\":\"command failed\"}"
                    }
                    writer.write(response.replace("\n", " "))
                    writer.write("\n")
                    writer.flush()
                }
            }
        } catch (e: Exception) {
            Log.i("DebugServer", "client disconnected: ${e.message}")
        }
    }
}
