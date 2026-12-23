///|
/// Compact UTF-8/TLV binary production wire format (`DGW1`, Little-Endian).
/// Keeps `deng_debug` / `dengui inspect` on JSON while eliminating UTF-16 <-> UTF-8
/// copying and outer-envelope string-key parsing on `host_step` and `read_rows`.
const DGW_VERSION : Byte = b'\x01'
const DGW_KIND_STEP : Byte = b'\x01'
const DGW_KIND_ROW_PAGE : Byte = b'\x02'
const DGW_KIND_ERROR : Byte = b'\x03'

const DGW_FLAG_CHANGED : Int32 = 1
const DGW_FLAG_OK : Int32 = 2

const DGW_TAG_REV : Byte = b'\x01'
const DGW_TAG_PENDING_EFFECTS : Byte = b'\x02'
const DGW_TAG_ACTIVE_SUBS : Byte = b'\x03'
const DGW_TAG_CHANGED_SLICE : Byte = b'\x04'
const DGW_TAG_SLICE_ENTRY : Byte = b'\x05'
const DGW_TAG_EFFECT_JSON : Byte = b'\x06'
const DGW_TAG_SUB_OP_JSON : Byte = b'\x07'
const DGW_TAG_CANCELLED_EFFECT : Byte = b'\x08'
const DGW_TAG_VIEW_MODEL_JSON : Byte = b'\x09'

const DGW_TAG_ROW_META : Byte = b'\x10'
const DGW_TAG_ROW_ITEM_JSON : Byte = b'\x11'
const DGW_TAG_ERROR_UTF8 : Byte = b'\x1F'

///|
#derive(Eq, Debug)
pub(all) struct BinarySliceEntry {
  key : String
  payload : Bytes
}

///|
#derive(Eq, Debug)
pub(all) struct BinaryStepFrame {
  ok : Bool
  error : String?
  rev : Int32
  changed : Bool
  pending_effects : Int32
  active_subscriptions : Int32
  changed_slices : Array[String]
  slices : Array[BinarySliceEntry]
  effects : Array[Bytes]
  sub_ops : Array[Bytes]
  cancelled_effects : Array[Int32]
  view_model : Bytes?
}

///|
#derive(Eq, Debug)
pub(all) struct BinaryRowPageFrame {
  ok : Bool
  error : String?
  rev : Int32
  generation : Int32
  offset : Int32
  total : Int32
  next_offset : Int32?
  items : Array[Bytes]
}

///|
fn write_u16_le(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
}

///|
fn write_i32_le(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 24) & 0xFF).to_byte())
}

///|
fn write_header(out : Array[Byte], kind : Byte, flags : Int32) -> Unit {
  out.push(b'D')
  out.push(b'G')
  out.push(b'W')
  out.push(b'1')
  out.push(DGW_VERSION)
  out.push(kind)
  write_u16_le(out, flags)
}

///|
fn write_tlv_bytes(out : Array[Byte], tag : Byte, payload : Bytes) -> Unit {
  out.push(tag)
  write_i32_le(out, payload.length())
  for b in payload {
    out.push(b)
  }
}

///|
fn write_tlv_i32(out : Array[Byte], tag : Byte, value : Int32) -> Unit {
  out.push(tag)
  write_i32_le(out, 4)
  write_i32_le(out, value)
}

///|
fn write_tlv_str(out : Array[Byte], tag : Byte, s : String) -> Unit {
  write_tlv_bytes(out, tag, @utf8.encode(s))
}

///|
fn write_tlv_slice_entry(
  out : Array[Byte],
  key : String,
  value_utf8 : Bytes,
) -> Unit {
  let key_bytes = @utf8.encode(key)
  let total_len = 2 + key_bytes.length() + value_utf8.length()
  out.push(DGW_TAG_SLICE_ENTRY)
  write_i32_le(out, total_len)
  write_u16_le(out, key_bytes.length())
  for b in key_bytes {
    out.push(b)
  }
  for b in value_utf8 {
    out.push(b)
  }
}

///|
/// Encode a `DGW1` ErrorReply frame (used by `Core` and `bridge`).
pub fn encode_binary_error(message : String) -> Bytes {
  let out : Array[Byte] = []
  write_header(out, DGW_KIND_ERROR, 0)
  write_tlv_str(out, DGW_TAG_ERROR_UTF8, message)
  Bytes::from_array(out)
}

///|
fn read_u16_le(frame : Bytes, offset : Int32) -> Int32 {
  frame[offset].to_int() | (frame[offset + 1].to_int() << 8)
}

///|
fn read_i32_le(frame : Bytes, offset : Int32) -> Int32 {
  frame[offset].to_int() |
  (frame[offset + 1].to_int() << 8) |
  (frame[offset + 2].to_int() << 16) |
  (frame[offset + 3].to_int() << 24)
}

///|
fn bytes_slice(frame : Bytes, start : Int32, len : Int32) -> Bytes {
  let out : Array[Byte] = Array(capacity=len)
  for i in 0..<len {
    out.push(frame[start + i])
  }
  Bytes::from_array(out)
}

///|
fn check_dgw_header(frame : Bytes) -> Result[(Byte, Int32), String] {
  if frame.length() < 8 {
    return Err("DGW1 frame too short")
  }
  if frame[0] != b'D' ||
    frame[1] != b'G' ||
    frame[2] != b'W' ||
    frame[3] != b'1' {
    return Err("invalid DGW1 magic")
  }
  if frame[4] != DGW_VERSION {
    return Err("unsupported DGW1 version")
  }
  Ok((frame[5], read_u16_le(frame, 6)))
}

///|
fn decode_utf8_str(data : Bytes, label : String) -> Result[String, String] {
  let text = @utf8.decode(data) catch {
    _ => return Err("invalid UTF-8 in \{label}")
  }
  Ok(text)
}

///|
/// Execute a state-changing host request and encode the reply as a compact
/// `DGW1` UTF-8/TLV binary frame without building an outer JSON envelope.
pub fn[Model, Event] Core::host_step_binary(
  self : Core[Model, Event],
  request : HostRequest,
) -> Bytes {
  let prev_wire_only = self.wire_only
  self.wire_only = !self.mirror
  let step = match request {
    Snapshot => self.snapshot()
    Dispatch(input) =>
      match self.dispatch_json(input) {
        Ok(step) => step
        Err(message) => {
          self.wire_only = prev_wire_only
          return encode_binary_error(message)
        }
      }
    Resolve(id, result) => self.resolve(id, result)
    SetEnvironment(env) => self.set_env_json(env)
  }
  self.wire_only = prev_wire_only
  let flags = DGW_FLAG_OK | (if step.changed { DGW_FLAG_CHANGED } else { 0 })
  let out : Array[Byte] = Array(capacity=256)
  write_header(out, DGW_KIND_STEP, flags)
  write_tlv_i32(out, DGW_TAG_REV, step.rev)
  write_tlv_i32(out, DGW_TAG_PENDING_EFFECTS, step.pending_effects)
  write_tlv_i32(out, DGW_TAG_ACTIVE_SUBS, step.active_subscriptions)
  for name in step.changed_slices {
    write_tlv_str(out, DGW_TAG_CHANGED_SLICE, name)
  }
  for key, _ in step.slices {
    let encoded = if self.step_wire.get(key) is Some(wire) {
      wire
    } else {
      self.materialize_slice(key).unwrap_or("null")
    }
    write_tlv_slice_entry(out, key, @utf8.encode(encoded))
  }
  for eff in step.effects {
    write_tlv_str(out, DGW_TAG_EFFECT_JSON, eff.to_json_value().stringify())
  }
  for op in step.sub_ops {
    write_tlv_str(out, DGW_TAG_SUB_OP_JSON, op.to_json_value().stringify())
  }
  for id in step.cancelled_effects {
    write_tlv_i32(out, DGW_TAG_CANCELLED_EFFECT, id)
  }
  if step.changed {
    let vm_str = if self.mirror && step.view_model is Object(vm) {
      let buf = StringBuilder()
      self.append_slices(buf, vm, delta=false)
      buf.to_string()
    } else if self.mirror {
      step.view_model.stringify()
    } else {
      self.last_vm_str
    }
    write_tlv_str(out, DGW_TAG_VIEW_MODEL_JSON, vm_str)
  }
  Bytes::from_array(out)
}

///|
/// Read a bounded page from an on-demand row source and encode the reply as a
/// `DGW1` `RowPageReply` (or `ErrorReply`) binary frame.
pub fn[Model, Event] Core::read_rows_binary(
  self : Core[Model, Event],
  key : String,
  offset~ : Int32 = 0,
  limit~ : Int32 = 20,
  generation? : Int32,
) -> Bytes {
  match self.read_rows(key, offset~, limit~, generation?) {
    Err(message) => encode_binary_error(message)
    Ok(page) => {
      let end = page.offset + page.items.length()
      let has_next = end < page.total
      let next_val = if has_next { end } else { -1 }
      let flags = DGW_FLAG_OK | (if has_next { DGW_FLAG_CHANGED } else { 0 })
      let out : Array[Byte] = Array(capacity=128)
      write_header(out, DGW_KIND_ROW_PAGE, flags)
      out.push(DGW_TAG_ROW_META)
      write_i32_le(out, 20)
      write_i32_le(out, page.rev)
      write_i32_le(out, page.generation)
      write_i32_le(out, page.offset)
      write_i32_le(out, page.total)
      write_i32_le(out, next_val)
      for item in page.items {
        write_tlv_str(out, DGW_TAG_ROW_ITEM_JSON, item.stringify())
      }
      Bytes::from_array(out)
    }
  }
}

///|
/// Decode a `DGW1` `StepReply` or `ErrorReply` frame.
pub fn decode_step_binary(frame : Bytes) -> Result[BinaryStepFrame, String] {
  let (kind, flags) = match check_dgw_header(frame) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  if kind == DGW_KIND_ERROR {
    let mut err_msg = ""
    let mut pos = 8
    while pos < frame.length() {
      if pos + 5 > frame.length() {
        return Err("truncated DGW1 TLV header")
      }
      let tag = frame[pos]
      let len = read_i32_le(frame, pos + 1)
      if len < 0 || pos + 5 + len > frame.length() {
        return Err("truncated DGW1 TLV payload")
      }
      if tag == DGW_TAG_ERROR_UTF8 {
        match decode_utf8_str(bytes_slice(frame, pos + 5, len), "error") {
          Ok(s) => err_msg = s
          Err(e) => return Err(e)
        }
      }
      pos = pos + 5 + len
    }
    return Ok({
      ok: false,
      error: Some(err_msg),
      rev: 0,
      changed: false,
      pending_effects: 0,
      active_subscriptions: 0,
      changed_slices: [],
      slices: [],
      effects: [],
      sub_ops: [],
      cancelled_effects: [],
      view_model: None,
    })
  }
  if kind != DGW_KIND_STEP {
    return Err("expected DGW1 StepReply or ErrorReply")
  }
  let ok = (flags & DGW_FLAG_OK) != 0
  let changed = (flags & DGW_FLAG_CHANGED) != 0
  let mut rev = 0
  let mut pending_effects = 0
  let mut active_subscriptions = 0
  let changed_slices : Array[String] = []
  let slices : Array[BinarySliceEntry] = []
  let effects : Array[Bytes] = []
  let sub_ops : Array[Bytes] = []
  let cancelled_effects : Array[Int32] = []
  let mut view_model : Bytes? = None
  let mut pos = 8
  while pos < frame.length() {
    if pos + 5 > frame.length() {
      return Err("truncated DGW1 TLV header")
    }
    let tag = frame[pos]
    let len = read_i32_le(frame, pos + 1)
    let start = pos + 5
    if len < 0 || start + len > frame.length() {
      return Err("truncated DGW1 TLV payload")
    }
    match tag {
      DGW_TAG_REV => {
        if len != 4 {
          return Err("invalid TAG_REV length")
        }
        rev = read_i32_le(frame, start)
      }
      DGW_TAG_PENDING_EFFECTS => {
        if len != 4 {
          return Err("invalid TAG_PENDING_EFFECTS length")
        }
        pending_effects = read_i32_le(frame, start)
      }
      DGW_TAG_ACTIVE_SUBS => {
        if len != 4 {
          return Err("invalid TAG_ACTIVE_SUBS length")
        }
        active_subscriptions = read_i32_le(frame, start)
      }
      DGW_TAG_CHANGED_SLICE =>
        match decode_utf8_str(bytes_slice(frame, start, len), "changed_slice") {
          Ok(s) => changed_slices.push(s)
          Err(e) => return Err(e)
        }
      DGW_TAG_SLICE_ENTRY => {
        if len < 2 {
          return Err("invalid TAG_SLICE_ENTRY length")
        }
        let key_len = read_u16_le(frame, start)
        if 2 + key_len > len {
          return Err("TAG_SLICE_ENTRY key exceeds payload")
        }
        let key = match
          decode_utf8_str(bytes_slice(frame, start + 2, key_len), "slice key") {
          Ok(s) => s
          Err(e) => return Err(e)
        }
        let payload = bytes_slice(frame, start + 2 + key_len, len - 2 - key_len)
        slices.push({ key, payload })
      }
      DGW_TAG_EFFECT_JSON => effects.push(bytes_slice(frame, start, len))
      DGW_TAG_SUB_OP_JSON => sub_ops.push(bytes_slice(frame, start, len))
      DGW_TAG_CANCELLED_EFFECT => {
        if len != 4 {
          return Err("invalid TAG_CANCELLED_EFFECT length")
        }
        cancelled_effects.push(read_i32_le(frame, start))
      }
      DGW_TAG_VIEW_MODEL_JSON =>
        view_model = Some(bytes_slice(frame, start, len))
      _ => ()
    }
    pos = start + len
  }
  Ok({
    ok,
    error: None,
    rev,
    changed,
    pending_effects,
    active_subscriptions,
    changed_slices,
    slices,
    effects,
    sub_ops,
    cancelled_effects,
    view_model,
  })
}

///|
/// Decode a `DGW1` `RowPageReply` or `ErrorReply` frame.
pub fn decode_row_page_binary(
  frame : Bytes,
) -> Result[BinaryRowPageFrame, String] {
  let (kind, flags) = match check_dgw_header(frame) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  if kind == DGW_KIND_ERROR {
    let mut err_msg = ""
    let mut pos = 8
    while pos < frame.length() {
      if pos + 5 > frame.length() {
        return Err("truncated DGW1 TLV header")
      }
      let tag = frame[pos]
      let len = read_i32_le(frame, pos + 1)
      if len < 0 || pos + 5 + len > frame.length() {
        return Err("truncated DGW1 TLV payload")
      }
      if tag == DGW_TAG_ERROR_UTF8 {
        match decode_utf8_str(bytes_slice(frame, pos + 5, len), "error") {
          Ok(s) => err_msg = s
          Err(e) => return Err(e)
        }
      }
      pos = pos + 5 + len
    }
    return Ok({
      ok: false,
      error: Some(err_msg),
      rev: 0,
      generation: 0,
      offset: 0,
      total: 0,
      next_offset: None,
      items: [],
    })
  }
  if kind != DGW_KIND_ROW_PAGE {
    return Err("expected DGW1 RowPageReply or ErrorReply")
  }
  let ok = (flags & DGW_FLAG_OK) != 0
  let mut rev = 0
  let mut generation = 0
  let mut offset = 0
  let mut total = 0
  let mut next_offset : Int32? = None
  let items : Array[Bytes] = []
  let mut pos = 8
  while pos < frame.length() {
    if pos + 5 > frame.length() {
      return Err("truncated DGW1 TLV header")
    }
    let tag = frame[pos]
    let len = read_i32_le(frame, pos + 1)
    let start = pos + 5
    if len < 0 || start + len > frame.length() {
      return Err("truncated DGW1 TLV payload")
    }
    match tag {
      DGW_TAG_ROW_META => {
        if len != 20 {
          return Err("invalid TAG_ROW_META length")
        }
        rev = read_i32_le(frame, start)
        generation = read_i32_le(frame, start + 4)
        offset = read_i32_le(frame, start + 8)
        total = read_i32_le(frame, start + 12)
        let n = read_i32_le(frame, start + 16)
        next_offset = if n >= 0 { Some(n) } else { None }
      }
      DGW_TAG_ROW_ITEM_JSON => items.push(bytes_slice(frame, start, len))
      _ => ()
    }
    pos = start + len
  }
  Ok({ ok, error: None, rev, generation, offset, total, next_offset, items })
}
