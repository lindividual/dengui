package ai.dengui.android

import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener

data class DengBinarySliceEntry(val key: String, val payload: ByteArray)

data class DengBinaryStepFrame(
  val ok: Boolean,
  val error: String?,
  val rev: Int,
  val changed: Boolean,
  val pendingEffects: Int,
  val activeSubscriptions: Int,
  val changedSlices: List<String>,
  val slices: List<DengBinarySliceEntry>,
  val effects: List<ByteArray>,
  val subOps: List<ByteArray>,
  val cancelledEffects: List<Int>,
  val viewModel: ByteArray?,
)

data class DengBinaryRowPage(
  val ok: Boolean,
  val error: String?,
  val rev: Int,
  val generation: Int,
  val offset: Int,
  val total: Int,
  val nextOffset: Int?,
  val items: List<ByteArray>,
)

internal object DengBinaryWire {
  private const val VERSION = 1
  private const val KIND_STEP = 1
  private const val KIND_ROW_PAGE = 2
  private const val KIND_ERROR = 3

  private const val FLAG_CHANGED = 1
  private const val FLAG_OK = 2

  private const val TAG_REV = 0x01
  private const val TAG_PENDING_EFFECTS = 0x02
  private const val TAG_ACTIVE_SUBS = 0x03
  private const val TAG_CHANGED_SLICE = 0x04
  private const val TAG_SLICE_ENTRY = 0x05
  private const val TAG_EFFECT_JSON = 0x06
  private const val TAG_SUB_OP_JSON = 0x07
  private const val TAG_CANCELLED_EFFECT = 0x08
  private const val TAG_VIEW_MODEL_JSON = 0x09

  private const val TAG_ROW_META = 0x10
  private const val TAG_ROW_ITEM_JSON = 0x11
  private const val TAG_ERROR_UTF8 = 0x1F

  private fun readU16LE(frame: ByteArray, offset: Int): Int =
    (frame[offset].toInt() and 0xFF) or ((frame[offset + 1].toInt() and 0xFF) shl 8)

  private fun readI32LE(frame: ByteArray, offset: Int): Int =
    (frame[offset].toInt() and 0xFF) or
      ((frame[offset + 1].toInt() and 0xFF) shl 8) or
      ((frame[offset + 2].toInt() and 0xFF) shl 16) or
      ((frame[offset + 3].toInt() and 0xFF) shl 24)

  private fun decodeHeader(frame: ByteArray): Pair<Int, Int> {
    require(frame.size >= 8) { "DGW1 frame too short" }
    require(
      frame[0] == 'D'.code.toByte() &&
        frame[1] == 'G'.code.toByte() &&
        frame[2] == 'W'.code.toByte() &&
        frame[3] == '1'.code.toByte(),
    ) { "invalid DGW1 magic" }
    val ver = frame[4].toInt() and 0xFF
    require(ver == VERSION) { "unsupported DGW1 version: $ver" }
    return (frame[5].toInt() and 0xFF) to readU16LE(frame, 6)
  }

  private fun decodeErrorMessage(frame: ByteArray): String {
    var msg = ""
    var pos = 8
    while (pos < frame.size) {
      require(pos + 5 <= frame.size) { "truncated DGW1 TLV header" }
      val tag = frame[pos].toInt() and 0xFF
      val len = readI32LE(frame, pos + 1)
      val start = pos + 5
      require(len >= 0 && start + len <= frame.size) { "truncated DGW1 TLV payload" }
      if (tag == TAG_ERROR_UTF8) {
        msg = String(frame, start, len, Charsets.UTF_8)
      }
      pos = start + len
    }
    return msg
  }

  fun decodeStep(frame: ByteArray): DengBinaryStepFrame {
    val (kind, flags) = decodeHeader(frame)
    if (kind == KIND_ERROR) {
      return DengBinaryStepFrame(
        ok = false,
        error = decodeErrorMessage(frame),
        rev = 0,
        changed = false,
        pendingEffects = 0,
        activeSubscriptions = 0,
        changedSlices = emptyList(),
        slices = emptyList(),
        effects = emptyList(),
        subOps = emptyList(),
        cancelledEffects = emptyList(),
        viewModel = null,
      )
    }
    require(kind == KIND_STEP) { "expected DGW1 StepReply or ErrorReply, got $kind" }
    val ok = (flags and FLAG_OK) != 0
    val changed = (flags and FLAG_CHANGED) != 0
    var rev = 0
    var pendingEffects = 0
    var activeSubscriptions = 0
    val changedSlices = ArrayList<String>()
    val slices = ArrayList<DengBinarySliceEntry>()
    val effects = ArrayList<ByteArray>()
    val subOps = ArrayList<ByteArray>()
    val cancelledEffects = ArrayList<Int>()
    var viewModel: ByteArray? = null

    var pos = 8
    while (pos < frame.size) {
      require(pos + 5 <= frame.size) { "truncated DGW1 TLV header" }
      val tag = frame[pos].toInt() and 0xFF
      val len = readI32LE(frame, pos + 1)
      val start = pos + 5
      require(len >= 0 && start + len <= frame.size) { "truncated DGW1 TLV payload" }
      when (tag) {
        TAG_REV -> {
          require(len == 4) { "invalid TAG_REV length: $len" }
          rev = readI32LE(frame, start)
        }
        TAG_PENDING_EFFECTS -> {
          require(len == 4) { "invalid TAG_PENDING_EFFECTS length: $len" }
          pendingEffects = readI32LE(frame, start)
        }
        TAG_ACTIVE_SUBS -> {
          require(len == 4) { "invalid TAG_ACTIVE_SUBS length: $len" }
          activeSubscriptions = readI32LE(frame, start)
        }
        TAG_CHANGED_SLICE -> changedSlices.add(String(frame, start, len, Charsets.UTF_8))
        TAG_SLICE_ENTRY -> {
          require(len >= 2) { "invalid TAG_SLICE_ENTRY length: $len" }
          val keyLen = readU16LE(frame, start)
          require(2 + keyLen <= len) { "TAG_SLICE_ENTRY key exceeds payload" }
          val key = String(frame, start + 2, keyLen, Charsets.UTF_8)
          val valStart = start + 2 + keyLen
          val valEnd = start + len
          slices.add(DengBinarySliceEntry(key, frame.copyOfRange(valStart, valEnd)))
        }
        TAG_EFFECT_JSON -> effects.add(frame.copyOfRange(start, start + len))
        TAG_SUB_OP_JSON -> subOps.add(frame.copyOfRange(start, start + len))
        TAG_CANCELLED_EFFECT -> {
          require(len == 4) { "invalid TAG_CANCELLED_EFFECT length: $len" }
          cancelledEffects.add(readI32LE(frame, start))
        }
        TAG_VIEW_MODEL_JSON -> viewModel = frame.copyOfRange(start, start + len)
      }
      pos = start + len
    }

    return DengBinaryStepFrame(
      ok = ok,
      error = null,
      rev = rev,
      changed = changed,
      pendingEffects = pendingEffects,
      activeSubscriptions = activeSubscriptions,
      changedSlices = changedSlices,
      slices = slices,
      effects = effects,
      subOps = subOps,
      cancelledEffects = cancelledEffects,
      viewModel = viewModel,
    )
  }

  fun decodeRowPage(frame: ByteArray): DengBinaryRowPage {
    val (kind, flags) = decodeHeader(frame)
    if (kind == KIND_ERROR) {
      return DengBinaryRowPage(
        ok = false,
        error = decodeErrorMessage(frame),
        rev = 0,
        generation = 0,
        offset = 0,
        total = 0,
        nextOffset = null,
        items = emptyList(),
      )
    }
    require(kind == KIND_ROW_PAGE) { "expected DGW1 RowPageReply or ErrorReply, got $kind" }
    val ok = (flags and FLAG_OK) != 0
    var rev = 0
    var generation = 0
    var offset = 0
    var total = 0
    var nextOffset: Int? = null
    val items = ArrayList<ByteArray>()

    var pos = 8
    while (pos < frame.size) {
      require(pos + 5 <= frame.size) { "truncated DGW1 TLV header" }
      val tag = frame[pos].toInt() and 0xFF
      val len = readI32LE(frame, pos + 1)
      val start = pos + 5
      require(len >= 0 && start + len <= frame.size) { "truncated DGW1 TLV payload" }
      when (tag) {
        TAG_ROW_META -> {
          require(len == 20) { "invalid TAG_ROW_META length: $len" }
          rev = readI32LE(frame, start)
          generation = readI32LE(frame, start + 4)
          offset = readI32LE(frame, start + 8)
          total = readI32LE(frame, start + 12)
          val n = readI32LE(frame, start + 16)
          nextOffset = if (n >= 0) n else null
        }
        TAG_ROW_ITEM_JSON -> items.add(frame.copyOfRange(start, start + len))
      }
      pos = start + len
    }

    return DengBinaryRowPage(
      ok = ok,
      error = null,
      rev = rev,
      generation = generation,
      offset = offset,
      total = total,
      nextOffset = nextOffset,
      items = items,
    )
  }

  fun rowPageToJson(page: DengBinaryRowPage): JSONObject {
    if (!page.ok) {
      return JSONObject().put("ok", false).put("error", page.error ?: "unknown error")
    }
    val arr = JSONArray()
    for (raw in page.items) {
      val text = String(raw, Charsets.UTF_8)
      arr.put(JSONTokener(text).nextValue())
    }
    return JSONObject()
      .put("ok", true)
      .put("rev", page.rev)
      .put("generation", page.generation)
      .put("offset", page.offset)
      .put("total", page.total)
      .put("items", arr)
      .put("next_offset", page.nextOffset ?: JSONObject.NULL)
  }
}
