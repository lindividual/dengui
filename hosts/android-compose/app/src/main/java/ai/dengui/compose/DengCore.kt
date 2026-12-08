package ai.dengui.compose

import android.os.Handler
import android.os.Looper
import android.util.Log
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

class DengCore(private val store: MirrorStore) {
    private data class Event(
        val type: Int,
        val handler: Int,
        val payload: String,
        val seq: Long,
    )

    private val events = LinkedBlockingQueue<Event>()
    private val wakePosted = AtomicBoolean(false)
    private val mainHandler = Handler(Looper.getMainLooper())

    companion object {
        init {
            System.loadLibrary("deng_core")
        }
    }

    fun start(homeDir: String, debugPort: Int) = nativeStart(homeDir, debugPort)

    fun postUiEvent(handler: Int, payload: String) {
        events.offer(Event(0, handler, payload, 0))
        onEventPosted?.invoke()
    }

    fun postKey(name: String) {
        events.offer(Event(1, 0, name, 0))
        onEventPosted?.invoke()
    }

    fun postInputFocused() {
        events.offer(Event(2, 0, "", 0))
    }

    fun postPlatformInfo(json: String) {
        events.offer(Event(5, 0, json, 0))
    }

    fun postGeometryFlush(outputSeq: Long, revision: Long) {
        // type 7: revision travels in the handler slot — it is small in practice
        events.offer(Event(7, revision.toInt(), "", outputSeq))
    }

    // Debug commands round-trip through the core thread: the MoonBit runtime
    // is single-threaded, so the command is queued like any other event and
    // the response arrives asynchronously via onDebugResponse. Serialized
    // with debugLock — the debug transport handles one command at a time.
    private val debugLock = Object()
    private var debugResponse: ArrayBlockingQueue<String>? = null

    fun debugCommand(line: String): String {
        synchronized(debugLock) {
            val slot = ArrayBlockingQueue<String>(1)
            debugResponse = slot
            events.offer(Event(6, 0, line, 0))
            return try {
                slot.poll(10, TimeUnit.SECONDS)
                    ?: "{\"ok\":false,\"error\":\"debug command timed out\"}"
            } finally {
                debugResponse = null
                onEventPosted?.invoke()
            }
        }
    }

    @Suppress("unused")
    private fun onDebugResponse(json: String) {
        debugResponse?.offer(json)
    }

    // Audio transport bridge. Positions flow in fire-and-forget; the intent
    // read is a blocking round-trip like debugCommand, called only from the
    // audio service's own thread. FIFO ordering means an intent read queued
    // after a ui event always observes the updated model.
    private val audioLock = Object()
    private var audioResponse: ArrayBlockingQueue<String>? = null

    fun audioIntent(): String {
        synchronized(audioLock) {
            val slot = ArrayBlockingQueue<String>(1)
            audioResponse = slot
            events.offer(Event(8, 0, "", 0))
            return try {
                slot.poll(2, TimeUnit.SECONDS) ?: ""
            } finally {
                audioResponse = null
            }
        }
    }

    fun postAudioPosition(position: Double) {
        events.offer(Event(9, 0, position.toString(), 0))
    }

    /** Enqueue an application-defined asynchronous platform fact. FIFO with
     * UI events; payload schema belongs to the application. */
    fun postHostEvent(payload: String) {
        events.offer(Event(10, 0, payload, 0))
        onEventPosted?.invoke()
    }

    @Suppress("unused")
    private fun onAudioIntent(json: String) {
        audioResponse?.offer(json)
    }

    // Lets the audio service reconcile immediately after model-changing
    // events instead of waiting for its next poll tick.
    var onEventPosted: (() -> Unit)? = null

    private fun postDrawAck(seq: Long) {
        events.offer(Event(3, 0, "", seq))
    }

    @Suppress("unused")
    private fun pollEvent(waitMillis: Long): Array<Any>? {
        val event = if (waitMillis < 0) {
            events.take()
        } else {
            events.poll(waitMillis, TimeUnit.MILLISECONDS)
        } ?: return null
        if (event.type == 4) wakePosted.set(false)
        return arrayOf(event.type, event.handler, event.payload, event.seq)
    }

    @Suppress("unused")
    private fun onOps(json: String) {
        mainHandler.post {
            val seq = store.apply(json)
            postDrawAck(seq)
        }
    }

    @Suppress("unused")
    private fun wakeup() {
        if (wakePosted.compareAndSet(false, true)) {
            events.offer(Event(4, 0, "", 0))
        }
    }

    @Suppress("unused")
    private fun onCoreExit(code: Int) {
        Log.i("DengCore", "MoonBit core exited with $code")
    }

    private external fun nativeStart(homeDir: String, debugPort: Int)
}
