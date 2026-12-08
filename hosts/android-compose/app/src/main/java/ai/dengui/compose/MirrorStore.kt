package ai.dengui.compose

import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.json.JSONArray
import org.json.JSONObject

class MirrorStore {
    class MirrorNode(
        val id: Int,
        var parentId: Int,
        val kind: String,
        val key: String,
        var index: Int,
        initialProps: JSONArray?,
        initialText: String,
        initialRaster: JSONObject?,
        initialOn: Map<String, Int>,
    ) {
        var props by mutableStateOf(initialProps)
        var text by mutableStateOf(initialText)
        var raster by mutableStateOf(initialRaster)
        var on by mutableStateOf(initialOn)
    }

    var revision by mutableLongStateOf(0L)
        private set

    var appliedInputSeq by mutableLongStateOf(0L)
        private set
    private var nextInputSeq = 0L

    fun postInputEvent(handler: Int, payload: String): Long {
        nextInputSeq += 1
        postUiEvent(handler, payload)
        return nextInputSeq
    }

    // Native geometry probe: frames of test-id nodes in root view pixels,
    // reported continuously by onGloballyPositioned. Mirrors the Apple
    // hosts' preference-flush ordering: a flush is emitted once the layout
    // pass for an applied output has reported, so wait_settle can require
    // geometry freshness instead of guessing.
    class Frame(val x: Float, val y: Float, val w: Float, val h: Float, val viewRevision: Long)
    val frames = mutableMapOf<String, Frame>()
    var frameFlushRevision = 0L
        private set
    private var lastAppliedSeq = 0L
    private var lastFlushedSeq = 0L
    private val mainHandler = Handler(Looper.getMainLooper())

    private val nodes = mutableMapOf<Int, MirrorNode>()
    private val childOrder = mutableMapOf<Int, MutableList<Int>>()
    lateinit var core: DengCore

    fun node(id: Int): MirrorNode? = nodes[id]

    fun childrenOf(parentId: Int): List<MirrorNode> {
        revision
        return childOrder[parentId].orEmpty().mapNotNull { nodes[it] }
    }


    fun consumesBack(): Boolean {
        revision
        return nodes.values.any { it.key == "chat" || it.key == "global-search" }
    }

    fun apply(json: String): Long {
        return try {
            val doc = JSONObject(json)
            if (doc.optInt("version", 0) != 1) return 0
            val ops = doc.optJSONArray("ops")
            if (ops != null) {
                for (i in 0 until ops.length()) applyOp(ops.optJSONObject(i))
            }
            appliedInputSeq = doc.optLong("input_seq", nextInputSeq)
            revision++
            val seq = doc.optLong("seq", 0)
            if (seq > 0) lastAppliedSeq = seq
            seq
        } catch (e: Exception) {
            Log.e("MirrorStore", "failed to apply semantic ops", e)
            0
        }
    }

    private fun applyOp(op: JSONObject?) {
        if (op == null) return
        val id = op.optInt("id", -1)
        if (id < 0) return
        when (op.optString("op")) {
            "create" -> {
                if (nodes.containsKey(id)) detachChild(id)
                val parentId = op.optInt("parent", 0)
                nodes[id] = MirrorNode(
                    id = id,
                    parentId = parentId,
                    kind = op.optString("kind", "column"),
                    key = op.optString("key", ""),
                    index = op.optInt("index", 0),
                    initialProps = op.optJSONArray("props"),
                    initialText = op.optString("text", ""),
                    initialRaster = op.optJSONObject("raster"),
                    initialOn = parseEvents(op.optJSONArray("on")),
                )
                insertChild(parentId, id, op.optInt("index", 0))
            }
            "update" -> {
                val node = nodes[id] ?: return
                val oldTestId = testIdOf(node)
                node.props = op.optJSONArray("props")
                node.text = op.optString("text", "")
                node.raster = op.optJSONObject("raster")
                node.on = parseEvents(op.optJSONArray("on"))
                val newTestId = testIdOf(node)
                if (oldTestId.isNotEmpty() && oldTestId != newTestId) {
                    frames.remove(oldTestId)
                }
            }
            "remove" -> removeSubtree(id)
            "move" -> {
                val node = nodes[id] ?: return
                val targetParent = op.optInt("parent", node.parentId)
                val targetIndex = op.optInt("index", node.index)
                detachChild(id)
                insertChild(targetParent, id, targetIndex)
            }
        }
    }

    private fun insertChild(parentId: Int, id: Int, index: Int) {
        val order = childOrder.getOrPut(parentId) { mutableListOf() }
        order.add(index.coerceIn(0, order.size), id)
        nodes[id]?.parentId = parentId
        renumber(parentId)
    }

    private fun detachChild(id: Int) {
        val node = nodes[id] ?: return
        val parentId = node.parentId
        childOrder[parentId]?.remove(id)
        renumber(parentId)
    }

    private fun renumber(parentId: Int) {
        childOrder[parentId]?.forEachIndexed { index, childId ->
            nodes[childId]?.index = index
        }
    }

    private fun removeSubtree(id: Int) {
        val childIds = childOrder[id].orEmpty().toList()
        childIds.forEach(::removeSubtree)
        val node = nodes[id]
        if (node != null) {
            val testId = testIdOf(node)
            if (testId.isNotEmpty()) frames.remove(testId)
        }
        childOrder.remove(id)
        detachChild(id)
        nodes.remove(id)
    }

    private fun testIdOf(node: MirrorNode): String {
        val props = node.props ?: return ""
        for (i in 0 until props.length()) {
            val item = props.optJSONObject(i) ?: continue
            if (item.optString("type") == "test-id") return item.optString("value", "")
        }
        return ""
    }

    private fun parseEvents(raw: JSONArray?): Map<String, Int> {
        val events = mutableMapOf<String, Int>()
        if (raw == null) return events
        for (i in 0 until raw.length()) {
            val pair = raw.optJSONArray(i) ?: continue
            if (pair.length() >= 2) events[pair.optString(0)] = pair.optInt(1)
        }
        return events
    }

    fun reportFrame(testId: String, x: Float, y: Float, w: Float, h: Float, viewRevision: Long) {
        frames[testId] = Frame(x, y, w, h, viewRevision)
        // The layout pass for the current mirror revision is reporting.
        // Post the flush behind the remaining position callbacks of this
        // pass; it reaches the core after the pass completed.
        if (viewRevision >= revision && lastAppliedSeq > lastFlushedSeq) {
            val seq = lastAppliedSeq
            lastFlushedSeq = seq
            mainHandler.post {
                frameFlushRevision++
                if (::core.isInitialized) core.postGeometryFlush(seq, frameFlushRevision)
            }
        }
    }

    fun geometryOutputSeq(): Long = lastFlushedSeq

    fun framesJson(density: Float): String {
        val arr = org.json.JSONArray()
        for ((testId, f) in frames) {
            arr.put(JSONObject()
                .put("test_id", testId)
                .put("x", f.x / density)
                .put("y", f.y / density)
                .put("w", f.w / density)
                .put("h", f.h / density))
        }
        return arr.toString()
    }

    fun postUiEvent(handler: Int, payload: String) {
        if (::core.isInitialized) core.postUiEvent(handler, payload)
    }

    fun postInputFocused() {
        if (::core.isInitialized) core.postInputFocused()
    }
}
