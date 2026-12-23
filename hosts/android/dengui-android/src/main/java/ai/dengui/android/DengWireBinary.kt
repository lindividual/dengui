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

  fun isDgw2(frame: ByteArray): Boolean =
    frame.size >= 5 &&
      frame[0] == 'D'.code.toByte() &&
      frame[1] == 'G'.code.toByte() &&
      frame[2] == 'W'.code.toByte() &&
      frame[3] == '2'.code.toByte()

  fun decodeStepV2(frame: ByteArray): DengDgw2StepFrame {
    require(frame.size >= 8) { "DGW2 frame too short" }
    require(isDgw2(frame)) { "invalid DGW2 magic" }
    val ver = frame[4].toInt() and 0xFF
    require(ver == 2) { "unsupported DGW2 version: $ver" }
    val kind = frame[5].toInt() and 0xFF
    val flags = readU16LE(frame, 6)
    if (kind == KIND_ERROR) {
      return DengDgw2StepFrame(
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
    require(kind == KIND_STEP) { "expected DGW2 StepReply or ErrorReply, got $kind" }
    val ok = (flags and FLAG_OK) != 0
    val changed = (flags and FLAG_CHANGED) != 0
    var rev = 0
    var pendingEffects = 0
    var activeSubscriptions = 0
    val changedSlices = ArrayList<String>()
    var strings: List<String> = emptyList()
    val slices = ArrayList<DengDgw2SliceEntry>()
    val effects = ArrayList<Any?>()
    val subOps = ArrayList<Any?>()
    val cancelledEffects = ArrayList<Int>()
    var viewModel: Any? = null

    var pos = 8
    while (pos < frame.size) {
      require(pos + 5 <= frame.size) { "truncated DGW2 TLV header" }
      val tag = frame[pos].toInt() and 0xFF
      val len = readI32LE(frame, pos + 1)
      val start = pos + 5
      require(len >= 0 && start + len <= frame.size) { "truncated DGW2 TLV payload" }
      val end = start + len
      when (tag) {
        0x0A -> {
          val r = DengDgw2Reader(frame, start, end, emptyList())
          strings = r.readStringTable()
        }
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
        TAG_CANCELLED_EFFECT -> {
          require(len == 4) { "invalid TAG_CANCELLED_EFFECT length: $len" }
          cancelledEffects.add(readI32LE(frame, start))
        }
        0x0B -> {
          val r = DengDgw2Reader(frame, start, end, strings)
          val key = r.readStrRef()
          slices.add(DengDgw2SliceEntry.Value(key, r.readBval()))
        }
        0x0C -> {
          val r = DengDgw2Reader(frame, start, end, strings)
          val key = r.readStrRef()
          slices.add(DengDgw2SliceEntry.Screen(key, r.readScreen()))
        }
        0x0D -> {
          val r = DengDgw2Reader(frame, start, end, strings)
          val key = r.readStrRef()
          slices.add(DengDgw2SliceEntry.Patch(key, r.readPatch()))
        }
        0x16 -> effects.add(DengDgw2Reader(frame, start, end, strings).readBval())
        0x17 -> subOps.add(DengDgw2Reader(frame, start, end, strings).readBval())
        0x19 -> viewModel = DengDgw2Reader(frame, start, end, strings).readBval()
      }
      pos = end
    }

    return DengDgw2StepFrame(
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
}

sealed interface DengBinaryListOp {
  data class Remove(val id: String) : DengBinaryListOp
  data class Move(val id: String, val index: Int) : DengBinaryListOp
  data class Insert(val index: Int, val item: DengUiItem) : DengBinaryListOp
}

data class DengBinaryListSectionPatch(
  val sheetId: String?,
  val sectionId: String,
  val ops: List<DengBinaryListOp>,
)

sealed interface DengBinaryPatchOp {
  data class ScreenTitle(val title: DengUiText) : DengBinaryPatchOp
  data class SelectedRow(val id: String?) : DengBinaryPatchOp
  data class Toast(val toast: DengUiToast?) : DengBinaryPatchOp
  data class Focus(val focus: DengUiFocus?) : DengBinaryPatchOp
  data class SlotTitle(val id: String, val title: DengUiText) : DengBinaryPatchOp
  data class SlotSubtitle(val id: String, val subtitle: DengUiText?) : DengBinaryPatchOp
  data class SlotValueText(val id: String, val value: DengUiText?) : DengBinaryPatchOp
  data class SlotNumber(val id: String, val value: Double) : DengBinaryPatchOp
  data class SlotLabelText(val id: String, val label: DengUiText?) : DengBinaryPatchOp
  data class SlotString(val id: String, val value: String) : DengBinaryPatchOp
  data class SlotErrorText(val id: String, val error: DengUiText?) : DengBinaryPatchOp
  data class SlotChoice(val id: String, val value: String?) : DengBinaryPatchOp
  data class SlotBool(val id: String, val value: Boolean) : DengBinaryPatchOp
  data class SlotProgress(val id: String, val completed: Int?, val label: DengUiText) : DengBinaryPatchOp
  data class ListOps(val patch: DengBinaryListSectionPatch) : DengBinaryPatchOp
}

data class DengBinaryValuesPatch(val ops: List<DengBinaryPatchOp>) {
  val hasListOps: Boolean get() = ops.any { it is DengBinaryPatchOp.ListOps }
}

sealed interface DengDgw2SliceEntry {
  data class Value(val key: String, val value: Any?) : DengDgw2SliceEntry
  data class Screen(val key: String, val screen: DengUiScreen) : DengDgw2SliceEntry
  data class Patch(val key: String, val patch: DengBinaryValuesPatch) : DengDgw2SliceEntry
}

data class DengDgw2StepFrame(
  val ok: Boolean,
  val error: String?,
  val rev: Int,
  val changed: Boolean,
  val pendingEffects: Int,
  val activeSubscriptions: Int,
  val changedSlices: List<String>,
  val slices: List<DengDgw2SliceEntry>,
  val effects: List<Any?>,
  val subOps: List<Any?>,
  val cancelledEffects: List<Int>,
  val viewModel: Any?,
)

private class DengDgw2Reader(
  private val bytes: ByteArray,
  private var pos: Int,
  private val end: Int,
  private val strings: List<String>,
) {
  fun readU8(): Int {
    require(pos < end) { "DGW2 truncated u8" }
    return bytes[pos++].toInt() and 0xFF
  }

  fun readU16LE(): Int {
    require(pos + 2 <= end) { "DGW2 truncated u16" }
    val v = (bytes[pos].toInt() and 0xFF) or ((bytes[pos + 1].toInt() and 0xFF) shl 8)
    pos += 2
    return v
  }

  fun readI32LE(): Int {
    require(pos + 4 <= end) { "DGW2 truncated i32" }
    val v = (bytes[pos].toInt() and 0xFF) or
      ((bytes[pos + 1].toInt() and 0xFF) shl 8) or
      ((bytes[pos + 2].toInt() and 0xFF) shl 16) or
      ((bytes[pos + 3].toInt() and 0xFF) shl 24)
    pos += 4
    return v
  }

  fun readF64LE(): Double {
    require(pos + 8 <= end) { "DGW2 truncated f64" }
    var bits = 0L
    for (i in 0 until 8) {
      bits = bits or ((bytes[pos + i].toLong() and 0xFFL) shl (i * 8))
    }
    pos += 8
    return java.lang.Double.longBitsToDouble(bits)
  }

  fun readUVarint(): Int {
    var result = 0
    var shift = 0
    while (shift < 35) {
      val b = readU8()
      result = result or ((b and 0x7F) shl shift)
      if ((b and 0x80) == 0) return result
      shift += 7
    }
    throw IllegalArgumentException("DGW2 uvarint overflow")
  }

  fun readStringTable(): List<String> {
    val count = readUVarint()
    val out = ArrayList<String>(count)
    repeat(count) {
      val len = readUVarint()
      require(len >= 0 && pos + len <= end) { "DGW2 truncated string table entry" }
      out.add(String(bytes, pos, len, Charsets.UTF_8))
      pos += len
    }
    return out
  }

  fun readStrRef(): String {
    val idx = readUVarint()
    require(idx in strings.indices) { "DGW2 string index out of bounds: $idx" }
    return strings[idx]
  }

  fun readBval(): Any? = when (val tag = readU8()) {
    0x00 -> JSONObject.NULL
    0x01 -> false
    0x02 -> true
    0x03 -> readI32LE()
    0x04 -> readF64LE()
    0x05 -> readStrRef()
    0x06 -> {
      val len = readUVarint()
      require(len >= 0 && pos + len <= end) { "DGW2 truncated inline string" }
      val s = String(bytes, pos, len, Charsets.UTF_8)
      pos += len
      s
    }
    0x07 -> {
      val count = readUVarint()
      JSONArray().also { arr -> repeat(count) { arr.put(readBval()) } }
    }
    0x08 -> {
      val count = readUVarint()
      JSONObject().also { obj ->
        repeat(count) {
          val k = readStrRef()
          obj.put(k, readBval())
        }
      }
    }
    else -> throw IllegalArgumentException("DGW2 unknown BVAL tag: $tag")
  }

  fun readText(): DengUiText = when (readU8()) {
    0 -> DengUiText.Literal(readStrRef())
    else -> {
      val key = readStrRef()
      val count = readUVarint()
      val args = LinkedHashMap<String, String>(count)
      repeat(count) {
        val k = readStrRef()
        args[k] = readStrRef()
      }
      DengUiText.Key(key, args)
    }
  }

  fun readIcon(): DengUiIcon? = when (val tag = readU8()) {
    0 -> null
    1 -> DengSemanticProtocol.builtinIconAt(readU8())?.let { DengUiIcon.fromWire(it) }
    2 -> DengUiIcon.Svg(readStrRef())
    3 -> DengUiIcon.Asset(readStrRef())
    else -> throw IllegalArgumentException("DGW2 unknown icon tag: $tag")
  }

  fun readConfirm(): DengUiConfirm {
    val flags = readU8()
    val title = readText()
    val confirmLabel = readText()
    val body = if ((flags and 1) != 0) readText() else null
    val cancelLabel = if ((flags and 2) != 0) readText() else null
    return DengUiConfirm(title, body, confirmLabel, cancelLabel, (flags and 4) != 0)
  }

  fun readAction(): DengUiAction {
    val flags = readU8()
    val ev = if ((flags and 1) != 0) readBval() as? JSONObject else null
    val openSheet = if ((flags and 2) != 0) readStrRef() else null
    val dismiss = (flags and 4) != 0
    val confirm = if ((flags and 8) != 0) readConfirm() else null
    return DengUiAction(ev, openSheet, dismiss, confirm)
  }

  fun readButton(): DengUiButton {
    val flags = readU8()
    val id = readStrRef()
    val label = readText()
    val role = DengUiButtonRole.fromBinaryOrdinal(readU8())
    val action = readAction()
    val icon = if ((flags and 1) != 0) readIcon() else null
    val look = if ((flags and 4) != 0) DengButtonLook.read(readBval() as? JSONObject) else null
    return DengUiButton(id, label, icon, role, (flags and 2) != 0, action, look)
  }

  fun readToast(): DengUiToast {
    val flags = readU8()
    val id = readStrRef()
    val message = readText()
    val tone = DengUiTone.fromBinaryOrdinal(readU8())
    val durationMs = readI32LE()
    val action = if ((flags and 1) != 0) readButton() else null
    val onDismiss = if ((flags and 2) != 0) readAction() else null
    return DengUiToast(id, message, tone, durationMs, action, onDismiss)
  }

  fun readFocus(): DengUiFocus = DengUiFocus(readStrRef(), readI32LE())

  fun readBanner(): DengUiBanner {
    val flags = readU8()
    val id = readStrRef()
    val text = readText()
    val tone = DengUiTone.fromBinaryOrdinal(readU8())
    val icon = if ((flags and 1) != 0) readIcon() else null
    val retryAction = if ((flags and 2) != 0) readAction() else null
    val retryLabel = if ((flags and 4) != 0) readText() else null
    return DengUiBanner(id, text, tone, icon, retryAction, retryLabel)
  }

  fun readChoice(): DengUiChoice {
    val flags = readU8()
    val value = readStrRef()
    val label = readText()
    val detail = if ((flags and 1) != 0) readText() else null
    val icon = if ((flags and 2) != 0) readIcon() else null
    return DengUiChoice(value, label, detail, icon)
  }

  fun readItem(): DengUiItem = when (val kind = readU8()) {
    0 -> {
      val flags = readU8()
      val id = readStrRef()
      val title = readText()
      val tone = DengUiTone.fromBinaryOrdinal(readU8())
      val subtitle = if ((flags and 1) != 0) readText() else null
      val value = if ((flags and 2) != 0) readText() else null
      val icon = if ((flags and 4) != 0) readIcon() else null
      val disabled = (flags and 8) != 0
      val action = if ((flags and 16) != 0) readAction() else null
      val actions = if ((flags and 32) != 0) List(readUVarint()) { readButton() } else emptyList()
      val accessory = if ((flags and 64) != 0) {
        (readBval() as? JSONObject)?.let { DengUiAccessory.fromJson(it) } ?: DengUiAccessory.Empty
      } else DengUiAccessory.Empty
      DengUiItem.Row(id, title, subtitle, value, icon, tone, accessory, disabled, action, actions)
    }
    1 -> {
      val flags = readU8()
      val id = readStrRef()
      val title = readText()
      val value = readF64LE()
      val min = readF64LE()
      val max = readF64LE()
      val step = readF64LE()
      val label = if ((flags and 1) != 0) readText() else null
      DengUiItem.Slider(id, title, value, min, max, step, label, (flags and 2) != 0)
    }
    2 -> {
      val flags = readU16LE()
      val id = readStrRef()
      val title = readText()
      val value = readStrRef()
      val placeholder = if ((flags and 1) != 0) readText() else null
      val keyboard = if ((flags and 32) != 0) DengUiKeyboard.fromBinaryOrdinal(readU8()) else DengUiKeyboard.Default
      val submitLabel = if ((flags and 64) != 0) DengUiSubmitLabel.fromBinaryOrdinal(readU8()) else DengUiSubmitLabel.Default
      val onSubmit = if ((flags and 8) != 0) readAction() else null
      val error = if ((flags and 16) != 0) readText() else null
      DengUiItem.TextField(id, title, value, placeholder, (flags and 2) != 0, 1, 1, (flags and 4) != 0, keyboard, submitLabel, onSubmit, error)
    }
    3 -> {
      val flags = readU8()
      val id = readStrRef()
      val title = readText()
      val value = readStrRef()
      val minLines = readI32LE()
      val maxLines = readI32LE()
      val placeholder = if ((flags and 1) != 0) readText() else null
      val error = if ((flags and 4) != 0) readText() else null
      DengUiItem.TextField(id, title, value, placeholder, (flags and 2) != 0, minLines, maxLines, error = error)
    }
    4 -> {
      val flags = readU8()
      val id = readStrRef()
      val title = readText()
      val subtitle = if ((flags and 2) != 0) readText() else null
      val action = readAction()
      DengUiItem.Toggle(id, title, subtitle, (flags and 1) != 0, action)
    }
    5 -> {
      val flags = readU8()
      val id = readStrRef()
      val title = readText()
      val value = readStrRef()
      val mode = DengUiDateMode.fromBinaryOrdinal(readU8())
      val min = if ((flags and 1) != 0) readStrRef() else null
      val max = if ((flags and 2) != 0) readStrRef() else null
      DengUiItem.DatePicker(id, title, value, mode, min, max, (flags and 4) != 0)
    }
    6 -> {
      val flags = readU8()
      val id = readStrRef()
      val title = readText()
      val selected = if ((flags and 1) != 0) readStrRef() else null
      val placeholder = if ((flags and 2) != 0) readText() else null
      val options = List(readUVarint()) { readChoice() }
      DengUiItem.SearchPicker(id, title, selected, options, placeholder, (flags and 4) != 0, (flags and 8) != 0)
    }
    7 -> {
      val flags = readU8()
      val id = readStrRef()
      val title = readText()
      val label = readText()
      val completed = if ((flags and 1) != 0) readI32LE() else null
      val total = readI32LE()
      DengUiItem.Progress(id, title, label, completed, total)
    }
    8 -> DengUiItem.Button(readButton())
    9 -> DengUiItem.Banner(readBanner())
    10 -> DengUiItem.Divider
    11 -> DengUiItem.fromJson(readBval() as JSONObject)
    else -> throw IllegalArgumentException("DGW2 unknown item kind: $kind")
  }

  fun readSection(): DengUiSection {
    val id = readStrRef()
    val flags = readU8()
    val header = if ((flags and 1) != 0) readText() else null
    val footer = if ((flags and 2) != 0) readText() else null
    val compJson = if ((flags and 16) != 0) readBval() as? JSONObject else null
    val items = List(readUVarint()) { readItem() }
    val composition = compJson?.let { DengNode.fromJson(it, items) }
    return DengUiSection(id, header, footer, items, composition, (flags and 4) != 0, (flags and 8) != 0)
  }

  fun readScreen(): DengUiScreen {
    val id = readStrRef()
    val title = readText()
    val titleMode = DengUiTitleMode.fromBinaryOrdinal(readU8())
    val flags = readU16LE()
    val sections = List(readUVarint()) { readSection() }
    val sheets = List(readUVarint()) {
      val sid = readStrRef()
      val stitle = readText()
      val ssecs = List(readUVarint()) { readSection() }
      DengUiSheet(sid, stitle, ssecs)
    }
    val selectedRow = if ((flags and 1) != 0) readStrRef() else null
    val rowSource = if ((flags and 2) != 0) readStrRef() else null
    val toast = if ((flags and 4) != 0) readToast() else null
    val focus = if ((flags and 8) != 0) readFocus() else null
    val search = if ((flags and 16) != 0) {
      val sflags = readU8()
      val sid = readStrRef()
      val sval = readStrRef()
      val placeholder = if ((sflags and 1) != 0) readText() else null
      val onSubmit = if ((sflags and 4) != 0) readAction() else null
      DengUiSearch(sid, sval, placeholder, (sflags and 2) != 0, onSubmit)
    } else null
    val refresh = if ((flags and 32) != 0) {
      val refreshing = readU8() != 0
      DengUiRefresh(readAction(), refreshing)
    } else null
    val labels = if ((flags and 64) != 0) DengUiLabels(readStrRef(), readStrRef(), readStrRef()) else null
    var style: DengUiStyle? = null
    var layout: List<DengUiGroup>? = null
    var sheetRows: Map<String, String> = emptyMap()
    var presentation: DengUiPresentation? = null
    var navigation: DengUiNavigation? = null
    var route: DengRoutePath? = null
    var allowsExit = false
    var motionTheme: DengMotionTheme? = null
    var shortcuts: List<DengUiShortcut> = emptyList()
    var floatingBars: DengUiFloatingBars? = null
    if ((flags and 128) != 0) {
      val extras = readBval() as? JSONObject
      if (extras != null) {
        extras.optJSONObject("style")?.let { style = DengUiStyle.fromJson(it) }
        extras.optJSONArray("layout")?.let { arr ->
          layout = List(arr.length()) { DengUiGroup.fromJson(arr.getJSONObject(it)) }
        }
        extras.optJSONObject("sheet_rows")?.let { sr ->
          sheetRows = buildMap {
            for (k in sr.keys()) put(k, sr.getString(k))
          }
        }
        extras.optJSONObject("presentation")?.let { presentation = DengUiPresentation.fromJson(it) }
        extras.optJSONObject("navigation")?.let { nav ->
          val section = nav.opt("section") as? String
          val selected = nav.opt("selected") as? String
          val rw = (nav.opt("rail_width") as? Number)?.toInt()
          if (section != null && selected != null && rw != null) {
            navigation = DengUiNavigation(
              section, selected, rw,
              nav.opt("style") as? String,
              nav.optJSONArray("destinations")?.let { ids -> List(ids.length()) { i -> ids.getString(i) } },
            )
          }
        }
        extras.optJSONObject("route")?.let { route = DengRoutePath.read(it) }
        allowsExit = extras.optBoolean("allows_exit", false)
        extras.optJSONObject("motion_theme")?.let { motionTheme = DengMotionTheme(it) }
        extras.optJSONArray("shortcuts")?.let { arr ->
          shortcuts = List(arr.length()) { DengUiShortcut.fromJson(arr.getJSONObject(it)) }
        }
        extras.optJSONObject("floating_bars")?.let {
          floatingBars = DengUiFloatingBars(it.opt("navigation") as? String, it.opt("toolbar") as? String)
        }
      }
    }
    return DengUiScreen(
      id = id,
      title = title,
      titleMode = titleMode,
      sections = sections,
      sheets = sheets,
      style = style,
      layout = layout,
      sheetRows = sheetRows,
      rowSource = rowSource,
      presentation = presentation,
      selectedRow = selectedRow,
      navigation = navigation,
      route = route,
      allowsExit = allowsExit,
      motionTheme = motionTheme,
      labels = labels,
      refresh = refresh,
      toast = toast,
      search = search,
      focus = focus,
      shortcuts = shortcuts,
      floatingBars = floatingBars,
    )
  }

  fun readPatch(): DengBinaryValuesPatch {
    val count = readUVarint()
    val ops = ArrayList<DengBinaryPatchOp>(count)
    repeat(count) {
      when (val op = readU8()) {
        0x01 -> ops.add(DengBinaryPatchOp.ScreenTitle(readText()))
        0x02 -> ops.add(DengBinaryPatchOp.SelectedRow(if (readU8() != 0) readStrRef() else null))
        0x03 -> ops.add(DengBinaryPatchOp.Toast(if (readU8() != 0) readToast() else null))
        0x04 -> ops.add(DengBinaryPatchOp.Focus(if (readU8() != 0) readFocus() else null))
        0x05 -> ops.add(DengBinaryPatchOp.SlotTitle(readStrRef(), readText()))
        0x06 -> {
          val id = readStrRef()
          ops.add(DengBinaryPatchOp.SlotSubtitle(id, if (readU8() != 0) readText() else null))
        }
        0x07 -> {
          val id = readStrRef()
          ops.add(DengBinaryPatchOp.SlotValueText(id, if (readU8() != 0) readText() else null))
        }
        0x08 -> ops.add(DengBinaryPatchOp.SlotNumber(readStrRef(), readF64LE()))
        0x09 -> {
          val id = readStrRef()
          ops.add(DengBinaryPatchOp.SlotLabelText(id, if (readU8() != 0) readText() else null))
        }
        0x0A -> ops.add(DengBinaryPatchOp.SlotString(readStrRef(), readStrRef()))
        0x0B -> {
          val id = readStrRef()
          ops.add(DengBinaryPatchOp.SlotErrorText(id, if (readU8() != 0) readText() else null))
        }
        0x0C -> {
          val id = readStrRef()
          ops.add(DengBinaryPatchOp.SlotChoice(id, if (readU8() != 0) readStrRef() else null))
        }
        0x0D -> ops.add(DengBinaryPatchOp.SlotBool(readStrRef(), readU8() != 0))
        0x0E -> {
          val id = readStrRef()
          val completed = if (readU8() != 0) readI32LE() else null
          ops.add(DengBinaryPatchOp.SlotProgress(id, completed, readText()))
        }
        0x0F -> {
          val sheetId = if (readU8() != 0) readStrRef() else null
          val sectionId = readStrRef()
          val listCount = readUVarint()
          val listOps = ArrayList<DengBinaryListOp>(listCount)
          repeat(listCount) {
            when (val lop = readU8()) {
              0 -> listOps.add(DengBinaryListOp.Remove(readStrRef()))
              1 -> listOps.add(DengBinaryListOp.Move(readStrRef(), readUVarint()))
              2 -> listOps.add(DengBinaryListOp.Insert(readUVarint(), readItem()))
              else -> throw IllegalArgumentException("DGW2 unknown list op: $lop")
            }
          }
          ops.add(DengBinaryPatchOp.ListOps(DengBinaryListSectionPatch(sheetId, sectionId, listOps)))
        }
        else -> throw IllegalArgumentException("DGW2 unknown patch op: $op")
      }
    }
    return DengBinaryValuesPatch(ops)
  }
}
