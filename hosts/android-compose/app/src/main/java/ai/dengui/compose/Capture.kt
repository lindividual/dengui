package ai.dengui.compose

import android.graphics.Bitmap
import android.graphics.Canvas
import android.util.Log
import android.view.View
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * Host-side native geometry probe, mirroring the Apple hosts: the debug
 * transport rewrites {"cmd":"native_layout"} into a host_native_layout
 * command carrying the frames the Compose mirror continuously records.
 * Response shaping stays in MoonBit, as does the ordering contract.
 */
object GeometryProbe {
    fun intercept(line: String, store: MirrorStore, density: Float): String? {
        val obj = try { JSONObject(line) } catch (e: Exception) { return null }
        if (obj.optString("cmd") != "native_layout") return null
        val result = JSONObject()
        result.put("cmd", "host_native_layout")
        result.put("coordinate_space", "root_view_logical_points")
        result.put("revision", store.frameFlushRevision)
        result.put("output_seq", store.geometryOutputSeq())
        result.put("view_revision", store.revision)
        result.put("frames", org.json.JSONArray(store.framesJson(density)))
        if (obj.has("request_id")) result.put("request_id", obj.opt("request_id"))
        return result.toString()
    }
}

/**
 * Host-side screenshot capture, mirroring hosts/apple/Capture.swift:
 * the debug transport intercepts {"cmd":"screenshot"} before it reaches
 * MoonBit, captures the view hierarchy into a PNG, and rewrites the line
 * into a host_capture_result command so the response shaping (and its
 * honest "not_compositor_proof" caveat) stays in one place in MoonBit.
 *
 * The path is on the device; fetch it with `adb pull`. This is deliberate
 * — inline base64 would bloat the line protocol by megabytes.
 */
object Capture {
    fun intercept(line: String, rootView: View?, defaultPath: String): String? {
        val obj = try { JSONObject(line) } catch (e: Exception) { return null }
        if (obj.optString("cmd") != "screenshot") return null

        val result = JSONObject()
        result.put("cmd", "host_capture_result")
        result.put("capture_kind", "view")
        if (obj.has("request_id")) result.put("request_id", obj.opt("request_id"))

        if (rootView == null) {
            result.put("capture_error", "no capturable view")
            return result.toString()
        }

        val requestedPath = obj.optString("path", "")
        val path = if (requestedPath.isEmpty()) defaultPath else requestedPath

        // drawing must happen on the UI thread; the debug client thread waits
        val latch = CountDownLatch(1)
        var error = ""
        var width = 0
        var height = 0
        var scale = 1f
        rootView.post {
            try {
                width = rootView.width
                height = rootView.height
                scale = rootView.resources.displayMetrics.density
                if (width <= 0 || height <= 0) {
                    error = "view has zero size"
                } else {
                    val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                    val canvas = Canvas(bitmap)
                    rootView.draw(canvas)
                    val file = File(path)
                    file.parentFile?.mkdirs()
                    FileOutputStream(file).use { out ->
                        bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
                    }
                    bitmap.recycle()
                }
            } catch (e: Exception) {
                Log.e("Capture", "capture failed", e)
                error = "capture failed: ${e.message?.take(80) ?: "unknown"}"
            } finally {
                latch.countDown()
            }
        }
        latch.await(5, TimeUnit.SECONDS)

        if (error.isNotEmpty()) {
            result.put("capture_error", error)
        } else {
            result.put("path", path)
            result.put("width", width / scale)
            result.put("height", height / scale)
            result.put("scale", scale.toDouble())
        }
        return result.toString()
    }
}
