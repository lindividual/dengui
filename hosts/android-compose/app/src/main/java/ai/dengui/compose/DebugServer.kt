package ai.dengui.compose

import android.util.Log
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.ServerSocket
import java.net.Socket
import kotlin.concurrent.thread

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
                        execute(effective)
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
