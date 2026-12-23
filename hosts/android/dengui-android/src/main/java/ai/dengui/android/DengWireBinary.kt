package ai.dengui.android

import androidx.compose.ui.graphics.Color
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener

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
  private const val VERSION = 2
  private const val KIND_STEP = 1
  private const val KIND_ROW_PAGE = 2
  private const val KIND_ERROR = 3

  private const val FLAG_CHANGED = 1
  private const val FLAG_OK = 2

  private const val TAG_REV = 0x01
  private const val TAG_PENDING_EFFECTS = 0x02
  private const val TAG_ACTIVE_SUBS = 0x03
  private const val TAG_CHANGED_SLICE = 0x04
  private const val TAG_CANCELLED_EFFECT = 0x08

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
    require(frame.size >= 8) { "DGW2 frame too short" }
    require(
      frame[0] == 'D'.code.toByte() &&
        frame[1] == 'G'.code.toByte() &&
        frame[2] == 'W'.code.toByte() &&
        frame[3] == '2'.code.toByte(),
    ) { "invalid DGW2 magic" }
    val ver = frame[4].toInt() and 0xFF
    require(ver == VERSION) { "unsupported DGW2 version: $ver" }
    return (frame[5].toInt() and 0xFF) to readU16LE(frame, 6)
  }

  private fun decodeErrorMessage(frame: ByteArray): String {
    var msg = ""
    var pos = 8
    while (pos < frame.size) {
      require(pos + 5 <= frame.size) { "truncated DGW2 TLV header" }
      val tag = frame[pos].toInt() and 0xFF
      val len = readI32LE(frame, pos + 1)
      val start = pos + 5
      require(len >= 0 && start + len <= frame.size) { "truncated DGW2 TLV payload" }
      if (tag == TAG_ERROR_UTF8) {
        msg = String(frame, start, len, Charsets.UTF_8)
      }
      pos = start + len
    }
    return msg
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
    require(kind == KIND_ROW_PAGE) { "expected DGW2 RowPageReply or ErrorReply, got $kind" }
    val ok = (flags and FLAG_OK) != 0
    var rev = 0
    var generation = 0
    var offset = 0
    var total = 0
    var nextOffset: Int? = null
    val items = ArrayList<ByteArray>()

    var pos = 8
    while (pos < frame.size) {
      require(pos + 5 <= frame.size) { "truncated DGW2 TLV header" }
      val tag = frame[pos].toInt() and 0xFF
      val len = readI32LE(frame, pos + 1)
      val start = pos + 5
      require(len >= 0 && start + len <= frame.size) { "truncated DGW2 TLV payload" }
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

  fun decodeStep(frame: ByteArray): DengDgw2StepFrame {
    val (kind, flags) = decodeHeader(frame)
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
  data class ScrollTo(val target: DengUiScrollTarget?) : DengBinaryPatchOp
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
    2 -> {
      val flags = readU8()
      val lineLimit = if ((flags and 1) != 0) readI32LE() else null
      val selectable = (flags and 2) != 0
      val count = readUVarint()
      val spans = List(count) {
        val sflags = readU8()
        val text = readStrRef()
        val tone = if ((sflags and 32) != 0) DengUiTone.fromBinaryOrdinal(readU8()) else null
        val link = if ((sflags and 64) != 0) readStrRef() else null
        DengUiTextSpan(
          text = text,
          bold = (sflags and 1) != 0,
          italic = (sflags and 2) != 0,
          code = (sflags and 4) != 0,
          strikethrough = (sflags and 8) != 0,
          underline = (sflags and 16) != 0,
          tone = tone,
          link = link,
        )
      }
      DengUiText.Rich(spans, lineLimit, selectable)
    }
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
    val content = if ((flags and 8) != 0) readNode() else null
    return DengUiButton(id, label, icon, role, (flags and 2) != 0, action, look, content)
  }

  private fun readNodePaint(): DengNode.Paint {
    val light = readI32LE()
    val dark = readI32LE()
    val opacity = readU8()
    return DengNode.Paint(light, dark, opacity)
  }

  private fun readNodeGradient(): DengNode.Gradient {
    val kind = if (readU8() == 1) "radial" else "linear"
    val angle = readI32LE()
    val cx = readI32LE()
    val cy = readI32LE()
    val stops = List(readUVarint()) { DengNode.GradientStop(readU8(), readNodePaint()) }
    return DengNode.Gradient(kind, angle, cx, cy, stops)
  }

  private fun readHostBinding(): DengHostBinding {
    val srcKinds = arrayOf("gesture", "scroll", "geometry", "interaction", "clock")
    val sk = readU8()
    val srcKind = if (sk < srcKinds.size) srcKinds[sk] else "clock"
    val srcId = readStrRef()
    val srcChan = readStrRef()
    val expr = when (readU8()) {
      0 -> {
        val ef = readU8()
        DengHostExpr(
          kind = "clamp",
          scale = if ((ef and 1) != 0) readF64LE() else null,
          offset = if ((ef and 2) != 0) readF64LE() else null,
          min = if ((ef and 4) != 0) readF64LE() else null,
          max = if ((ef and 8) != 0) readF64LE() else null,
        )
      }
      1 -> {
        val stops = List(readUVarint()) { readF64LE() to readF64LE() }
        DengHostExpr(kind = "interpolate", stops = stops)
      }
      else -> {
        val ef = readU8()
        DengHostExpr(
          kind = "spring",
          scale = if ((ef and 1) != 0) readF64LE() else null,
          offset = if ((ef and 2) != 0) readF64LE() else null,
          stiffness = if ((ef and 4) != 0) readF64LE() else null,
          damping = if ((ef and 8) != 0) readF64LE() else null,
        )
      }
    }
    val target = readStrRef()
    return DengHostBinding(DengHostVarSource(srcKind, srcId, srcChan), expr, target)
  }

  private fun readShaderUniform(): DengShaderUniform {
    val name = readStrRef()
    return when (readU8()) {
      0 -> DengShaderUniform(name = name, kind = "float", value = readF64LE())
      1 -> DengShaderUniform(name = name, kind = "vec2", x = readF64LE(), y = readF64LE())
      else -> DengShaderUniform(name = name, kind = "color", paint = readNodePaint())
    }
  }

  private fun readNodeModifier(): DengNode.NodeModifier {
    val curves = arrayOf("linear", "ease_in", "ease_out", "ease_in_out", "spring")
    val roles = arrayOf("button", "header", "link", "image", "summary")
    return when (val k = readU8()) {
      0 -> {
        val mf = readU8()
        DengNode.NodeModifier(
          "padding",
          top = if ((mf and 1) != 0) readUVarint() else null,
          trailing = if ((mf and 2) != 0) readUVarint() else null,
          bottom = if ((mf and 4) != 0) readUVarint() else null,
          leading = if ((mf and 8) != 0) readUVarint() else null,
        )
      }
      1 -> DengNode.NodeModifier("background", paint = readNodePaint())
      2 -> DengNode.NodeModifier("gradient", gradient = readNodeGradient())
      3 -> {
        val o = readU8()
        DengNode.NodeModifier("material", material = if (o == 0) "thin" else if (o == 2) "thick" else "regular")
      }
      4 -> {
        val p = readNodePaint()
        val mf = readU8()
        DengNode.NodeModifier(
          "border",
          paint = p,
          width = if ((mf and 1) != 0) readUVarint() else null,
          radius = if ((mf and 2) != 0) readUVarint() else null,
        )
      }
      5 -> DengNode.NodeModifier("clip_rounded", radius = readUVarint())
      6 -> DengNode.NodeModifier("clip_circle")
      7 -> DengNode.NodeModifier("shadow", elevation = readU8())
      8, 9, 10 -> {
        val name = if (k == 8) "size" else if (k == 9) "min_size" else "max_size"
        val mf = readU8()
        DengNode.NodeModifier(
          name,
          width = if ((mf and 1) != 0) readUVarint() else null,
          height = if ((mf and 2) != 0) readUVarint() else null,
        )
      }
      11 -> DengNode.NodeModifier("aspect_ratio", ratio = readF64LE().toFloat())
      12 -> DengNode.NodeModifier("opacity", alpha = readF64LE().toFloat())
      13 -> {
        val mf = readU8()
        DengNode.NodeModifier(
          "offset",
          x = if ((mf and 1) != 0) readI32LE() else null,
          y = if ((mf and 2) != 0) readI32LE() else null,
        )
      }
      14 -> DengNode.NodeModifier("scale", factor = readF64LE().toFloat())
      15 -> DengNode.NodeModifier("rotation", degrees = readF64LE().toFloat())
      16 -> {
        val id = readStrRef()
        val act = (readBval() as? JSONObject)?.let(DengUiAction::fromJson)
        DengNode.NodeModifier("on_tap", id = id, action = act)
      }
      17 -> {
        val btns = List(readUVarint()) { DengUiButton.fromJson(readBval() as JSONObject) }
        DengNode.NodeModifier("context_menu", actions = btns)
      }
      18 -> {
        val lead = List(readUVarint()) { DengUiButton.fromJson(readBval() as JSONObject) }
        val trail = List(readUVarint()) { DengUiButton.fromJson(readBval() as JSONObject) }
        DengNode.NodeModifier("swipe_actions", leadingActions = lead, trailingActions = trail)
      }
      19 -> {
        val co = readU8()
        val curve = if (co < curves.size) curves[co] else "spring"
        val mf = readU8()
        DengNode.NodeModifier(
          "animate",
          ms = if ((mf and 1) != 0) readUVarint() else null,
          curve = curve,
          stiffness = if ((mf and 2) != 0) readF64LE().toFloat() else null,
          damping = if ((mf and 4) != 0) readF64LE().toFloat() else null,
        )
      }
      20 -> {
        val co = readU8()
        val curve = if (co < curves.size) curves[co] else "spring"
        val mf = readU8()
        DengNode.NodeModifier(
          "transition",
          fade = if ((mf and 1) != 0) (readU8() != 0) else null,
          x = if ((mf and 2) != 0) readI32LE() else null,
          y = if ((mf and 4) != 0) readI32LE() else null,
          factor = if ((mf and 8) != 0) readF64LE().toFloat() else null,
          ms = if ((mf and 16) != 0) readUVarint() else null,
          curve = curve,
          stiffness = if ((mf and 32) != 0) readF64LE().toFloat() else null,
          damping = if ((mf and 64) != 0) readF64LE().toFloat() else null,
        )
      }
      21 -> {
        val id = readStrRef()
        val group = if (readU8() != 0) readStrRef() else null
        DengNode.NodeModifier("matched_id", id = id, group = group)
      }
      22 -> DengNode.NodeModifier("draggable", id = readStrRef(), dragType = readStrRef(), payload = readStrRef())
      23 -> {
        val id = readStrRef()
        val acc = List(readUVarint()) { readStrRef() }
        val act = if (readU8() != 0) (readBval() as? JSONObject)?.let(DengUiAction::fromJson) else null
        DengNode.NodeModifier("drop_target", id = id, action = act, accepts = acc)
      }
      24 -> DengNode.NodeModifier("host_bind", bindings = List(readUVarint()) { readHostBinding() })
      25 -> {
        val id = readStrRef()
        val us = List(readUVarint()) { readShaderUniform() }
        val bs = List(readUVarint()) { readHostBinding() }
        DengNode.NodeModifier("effect", id = id, uniforms = us, bindings = bs)
      }
      26 -> {
        val mask = readU8()
        DengNode.NodeModifier(
          "safe_area_inset",
          safeTop = if ((mask and 1) != 0) true else null,
          safeTrailing = if ((mask and 2) != 0) true else null,
          safeBottom = if ((mask and 4) != 0) true else null,
          safeLeading = if ((mask and 8) != 0) true else null,
        )
      }
      27 -> {
        val mask = readU8()
        DengNode.NodeModifier(
          "hover_style",
          paint = if ((mask and 1) != 0) readNodePaint() else null,
          factor = if ((mask and 2) != 0) readF64LE().toFloat() else null,
          alpha = if ((mask and 4) != 0) readF64LE().toFloat() else null,
        )
      }
      else -> {
        val mask = readU8()
        val lbl = if ((mask and 1) != 0) (readBval() as? JSONObject)?.let(DengUiText::fromJson) else null
        val hnt = if ((mask and 2) != 0) (readBval() as? JSONObject)?.let(DengUiText::fromJson) else null
        val r = if ((mask and 4) != 0) {
          val ro = readU8()
          if (ro < roles.size) roles[ro] else "summary"
        } else null
        DengNode.NodeModifier("accessibility", label = lbl, hint = hnt, role = r)
      }
    }
  }

  fun readNode(): DengNode {
    val kinds = arrayOf("column", "row", "overlay", "wrap", "scroll", "pager", "refresh", "spacer", "text", "image", "custom", "item")
    val aligns = arrayOf("start", "center", "end", "stretch")
    val axes = arrayOf("", "horizontal", "vertical")
    val snaps = arrayOf(null, "page", "aligned")
    val ko = readU8()
    val kind = if (ko < kinds.size) kinds[ko] else "item"
    val meta = readU8()
    val align = aligns[meta and 3]
    val axis = axes[(meta ushr 2) and 3]
    val snap = snaps[(meta ushr 4) and 3]
    val flags = readU16LE()
    val slot = if ((flags and 1) != 0) readUVarint() else -1
    val gap = if ((flags and 2) != 0) readUVarint() else 0
    val runGap = if ((flags and 4) != 0) readUVarint() else 0
    val below = if ((flags and 8) != 0) readUVarint() else 0
    val weight = if ((flags and 16) != 0) readUVarint() else 0
    val children = if ((flags and 32) != 0) List(readUVarint()) { readNode() } else emptyList()
    val typography = if ((flags and 64) != 0) {
      val size = readUVarint()
      val tw = readUVarint()
      val lh = readF64LE().toFloat()
      val tr = readF64LE().toFloat()
      val heading = readU8()
      val tf = readU8()
      val color = if ((tf and 1) != 0) readNodePaint() else null
      val grad = if ((tf and 2) != 0) readNodeGradient() else null
      DengNode.Typography(size, tw, lh, tr, color, heading, grad)
    } else null
    val image = if ((flags and 128) != 0) {
      DengNode.Asset(readStrRef(), readStrRef(), if (readU8() == 1) "cover" else "contain", readF64LE().toFloat())
    } else null
    val custom = if ((flags and 256) != 0) {
      DengNode.CustomSlot(readStrRef(), readStrRef(), readF64LE().toFloat())
    } else null
    val control = if ((flags and 512) != 0) {
      val cv = readU8()
      val styles = arrayOf("automatic", "plain", "outlined", "filled")
      DengNode.Control(styles[cv and 3], (cv and 4) != 0)
    } else null
    val caption = if ((flags and 1024) != 0) (readBval() as? JSONObject)?.let(DengUiText::fromJson) else null
    val gesture = if ((flags and 2048) != 0) (readBval() as? JSONObject)?.let(DengGestureSpec::read) else null
    val pager = if ((flags and 4096) != 0) {
      (readBval() as? JSONObject)?.let { o ->
        val acts = o.getJSONArray("actions")
        DengNode.Pager(o.getString("id"), o.getInt("selected"), List(acts.length()) { DengUiAction.fromJson(acts.getJSONObject(it)) })
      }
    } else null
    val refresh = if ((flags and 8192) != 0) {
      (readBval() as? JSONObject)?.let { o ->
        DengNode.Refresh(o.getString("id"), o.getBoolean("refreshing"), DengUiAction.fromJson(o.getJSONObject("action")))
      }
    } else null
    val modifiers = if ((flags and 16384) != 0) List(readUVarint()) { readNodeModifier() } else emptyList()
    return DengNode(
      kind, slot, children, gap, runGap, align, axis, below, weight,
      typography, image, control, caption, custom, gesture, pager, refresh, modifiers, snap,
    )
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

  fun readScrollTarget(): DengUiScrollTarget {
    val id = readStrRef()
    val anchor = DengUiScrollAnchor.fromBinaryOrdinal(readU8())
    val animated = readU8() != 0
    val seq = readI32LE()
    return DengUiScrollTarget(id, anchor, animated, seq)
  }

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

  fun readAccessory(): DengUiAccessory = when (val tag = readU8()) {
    0 -> DengUiAccessory.Empty
    1 -> DengUiAccessory.Chevron
    2 -> DengUiAccessory.Checkmark
    3 -> DengUiAccessory.Badge(readText())
    else -> throw IllegalArgumentException("DGW2 unknown accessory tag: $tag")
  }

  fun readPalette(): DengUiPalette = DengUiPalette(
    Color(readI32LE() or 0xff000000.toInt()),
    Color(readI32LE() or 0xff000000.toInt()),
    Color(readI32LE() or 0xff000000.toInt()),
    Color(readI32LE() or 0xff000000.toInt()),
    Color(readI32LE() or 0xff000000.toInt()),
  )

  fun readStyle(): DengUiStyle = DengUiStyle(
    light = readPalette(),
    dark = readPalette(),
    inset = readI32LE(),
    gap = readI32LE(),
    radius = readI32LE(),
    minColumn = readI32LE(),
    maxWidth = readI32LE(),
    motionMs = readI32LE(),
    serif = readU8() != 0,
  )

  fun readGroup(): DengUiGroup {
    val count = readI32LE()
    val columns = readI32LE()
    val minColumn = readI32LE()
    val ms = readI32LE()
    val curve = when (readU8()) {
      0 -> "Linear"
      2 -> "EaseInOut"
      else -> "EaseOut"
    }
    val fade = readU8() != 0
    val rise = readI32LE()
    val scale = readI32LE()
    return DengUiGroup(count, columns, minColumn, DengUiMotion(ms, curve, fade, rise, scale))
  }

  fun readNavigation(): DengUiNavigation {
    val nflags = readU8()
    val section = readStrRef()
    val selected = readStrRef()
    val railWidth = readI32LE()
    val style = if ((nflags and 1) != 0) readStrRef() else null
    val destinations = if ((nflags and 2) != 0) List(readUVarint()) { readStrRef() } else null
    return DengUiNavigation(section, selected, railWidth, style, destinations)
  }

  fun readFloatingBars(): DengUiFloatingBars {
    val bflags = readU8()
    val navigation = if ((bflags and 1) != 0) readStrRef() else null
    val toolbar = if ((bflags and 2) != 0) readStrRef() else null
    return DengUiFloatingBars(navigation, toolbar)
  }

  fun readPresentation(): DengUiPresentation? {
    val pflags = readU8()
    val id = readStrRef()
    val ev = readBval() as? JSONObject
    val split = (pflags and 1) != 0
    val placement = if ((pflags and 2) != 0) {
      when (readU8()) {
        1 -> "bottom"
        2 -> "fullscreen"
        else -> null
      }
    } else null
    if (id.isEmpty() || ev == null || ev.length() != 1 || !ev.has("event")) return null
    return DengUiPresentation(id, DengUiAction(ev, null, false, null), split, placement)
  }

  fun readRoute(): Pair<DengRoutePath, Boolean> {
    val rflags = readU8()
    val presented = (rflags and 1) != 0
    val allowsExit = (rflags and 2) != 0
    val version = readI32LE()
    val tab = readI32LE()
    val path = List(readUVarint()) { readI32LE() }
    val retainedList = List(readUVarint()) { readI32LE() }
    val retainedSet = retainedList.toSet()
    return DengRoutePath(
      version = version,
      tab = tab,
      path = path,
      retained = retainedSet,
      presented = presented,
      duplicateRetained = retainedList.size != retainedSet.size,
    ) to allowsExit
  }

  fun readMotionTheme(): DengMotionTheme {
    val obj = JSONObject()
      .put("route_ms", readI32LE())
      .put("tab_ms", readI32LE())
      .put("card_ms", readI32LE())
      .put("fade_ms", readI32LE())
      .put("press_ms", readI32LE())
      .put("release_ms", readI32LE())
      .put("press_percent", readI32LE())
      .put("parallax_percent", readI32LE())
      .put("corner", readI32LE())
    return DengMotionTheme(obj)
  }

  fun readShortcut(): DengUiShortcut {
    val sflags = readU8()
    val id = readStrRef()
    val key = readStrRef()
    val modifiers = List(readUVarint()) { DengUiKeyModifier.fromBinaryOrdinal(readU8()) }
    val action = readAction()
    val label = if ((sflags and 1) != 0) readText() else null
    return DengUiShortcut(id, key, modifiers, label, action, (sflags and 2) != 0)
  }

  fun readNavStack(): DengUiNavStack {
    val entries = List(readUVarint()) {
      val id = readStrRef()
      val title = readText()
      val sections = List(readUVarint()) { readSection() }
      DengUiNavEntry(id, title, sections)
    }
    val onPop = readAction()
    return DengUiNavStack(entries, onPop)
  }

  fun readPopover(): DengUiPopover {
    val id = readStrRef()
    val anchorId = readStrRef()
    val edge = when (readU8()) {
      0 -> "top"
      1 -> "bottom"
      2 -> "leading"
      3 -> "trailing"
      else -> "bottom"
    }
    val sections = List(readUVarint()) { readSection() }
    val onDismiss = readAction()
    return DengUiPopover(id, anchorId, edge, sections, onDismiss)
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
      val accessory = if ((flags and 64) != 0) readAccessory() else DengUiAccessory.Empty
      val content = if ((flags and 128) != 0) readNode() else null
      DengUiItem.Row(id, title, subtitle, value, icon, tone, accessory, disabled, action, actions, content)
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
    12 -> {
      val id = readStrRef()
      val title = readText()
      val style = DengUiPickerStyle.fromBinaryOrdinal(readU8())
      val selected = readStrRef()
      val options = List(readUVarint()) { DengUiOption(readStrRef(), readText(), readAction()) }
      DengUiItem.Picker(id, title, style, selected, options)
    }
    13 -> {
      val flags = readU8()
      val id = readStrRef()
      val title = readText()
      val icon = if ((flags and 1) != 0) readIcon() else null
      val actions = List(readUVarint()) { readButton() }
      val content = if ((flags and 4) != 0) readNode() else null
      DengUiItem.Menu(id, title, icon, (flags and 2) != 0, actions, content)
    }
    14 -> {
      val flags = readU8()
      val id = readStrRef()
      val title = readText()
      val columns = List(readUVarint()) {
        val cflags = readU8()
        val cid = readStrRef()
        val ctitle = readText()
        val align = if ((cflags and 4) != 0) DengUiColumnAlign.fromBinaryOrdinal(readU8()) else DengUiColumnAlign.Start
        val width = if ((cflags and 2) != 0) readI32LE() else null
        DengUiTableColumn(cid, ctitle, align, (cflags and 1) != 0, width)
      }
      val rows = List(readUVarint()) {
        val rflags = readU8()
        val rid = readStrRef()
        val cells = List(readUVarint()) { readText() }
        val action = if ((rflags and 1) != 0) readAction() else null
        val cellContents = if ((rflags and 2) != 0) {
          val ccCount = readUVarint()
          val cc = LinkedHashMap<Int, DengNode>(ccCount)
          repeat(ccCount) {
            val colIdx = readUVarint()
            cc[colIdx] = readNode()
          }
          cc
        } else emptyMap()
        DengUiTableRow(rid, cells, action, cellContents)
      }
      val sort = if ((flags and 1) != 0) {
        DengUiTableSort(readStrRef(), DengUiSortDirection.fromBinaryOrdinal(readU8()))
      } else null
      DengUiItem.Table(id, title, columns, rows, sort, (flags and 2) != 0)
    }
    else -> throw IllegalArgumentException("DGW2 unknown item kind: $kind")
  }

  fun readSection(): DengUiSection {
    val id = readStrRef()
    val flags = readU8()
    val header = if ((flags and 1) != 0) readText() else null
    val footer = if ((flags and 2) != 0) readText() else null
    val composition = if ((flags and 16) != 0) readNode() else null
    val grid = if ((flags and 32) != 0) {
      val gflags = readU8()
      val cols = if ((gflags and 1) != 0) readI32LE() else null
      val minW = if ((gflags and 2) != 0) readI32LE() else null
      val spacing = readI32LE()
      DengUiGridLayout(columns = cols, minWidth = minW, spacing = spacing)
    } else null
    val items = List(readUVarint()) { readItem() }
    return DengUiSection(id, header, footer, items, composition, (flags and 4) != 0, (flags and 8) != 0, grid)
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
    var navStack: DengUiNavStack? = null
    var popover: DengUiPopover? = null
    val scrollTo = if ((flags and 256) != 0) readScrollTarget() else null
    if ((flags and 512) != 0) style = readStyle()
    if ((flags and 1024) != 0) layout = List(readUVarint()) { readGroup() }
    if ((flags and 2048) != 0) navigation = readNavigation()
    if ((flags and 4096) != 0) floatingBars = readFloatingBars()
    if ((flags and 8192) != 0) presentation = readPresentation()
    if ((flags and 16384) != 0) {
      val extFlags = readU8()
      if ((extFlags and 1) != 0) {
        val (r, exit) = readRoute()
        route = r
        allowsExit = exit
      }
      if ((extFlags and 2) != 0) motionTheme = readMotionTheme()
      if ((extFlags and 4) != 0) {
        val count = readUVarint()
        sheetRows = buildMap(count) {
          repeat(count) { put(readStrRef(), readStrRef()) }
        }
      }
      if ((extFlags and 8) != 0) shortcuts = List(readUVarint()) { readShortcut() }
      if ((extFlags and 16) != 0) navStack = readNavStack()
      if ((extFlags and 32) != 0) popover = readPopover()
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
      scrollTo = scrollTo,
      shortcuts = shortcuts,
      floatingBars = floatingBars,
      navStack = navStack,
      popover = popover,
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
        0x10 -> ops.add(DengBinaryPatchOp.ScrollTo(if (readU8() != 0) readScrollTarget() else null))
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
