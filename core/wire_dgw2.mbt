///|
/// Zero-JSON `DGW2` binary wire format (Little-Endian, frame-level UTF-8 string table).
/// Keeps `DGW1` (`core/wire_binary.mbt`) and `deng_debug` JSON completely unchanged.
pub let dgw2_version : Byte = b'\x02'

///|
pub let dgw2_kind_step : Byte = b'\x01'

///|
pub let dgw2_kind_row_page : Byte = b'\x02'

///|
pub let dgw2_kind_error : Byte = b'\x03'

///|
pub let dgw2_flag_changed : Int32 = 1

///|
pub let dgw2_flag_ok : Int32 = 2

///|
pub let dgw2_tag_rev : Byte = b'\x01'

///|
pub let dgw2_tag_pending_effects : Byte = b'\x02'

///|
pub let dgw2_tag_active_subs : Byte = b'\x03'

///|
pub let dgw2_tag_changed_slice : Byte = b'\x04'

///|
pub let dgw2_tag_cancelled_effect : Byte = b'\x08'

///|
pub let dgw2_tag_string_table : Byte = b'\x0A'

///|
pub let dgw2_tag_slice_bin_value : Byte = b'\x0B'

///|
pub let dgw2_tag_slice_screen_bin : Byte = b'\x0C'

///|
pub let dgw2_tag_slice_patch_bin : Byte = b'\x0D'

///|
pub let dgw2_tag_effect_bval : Byte = b'\x16'

///|
pub let dgw2_tag_sub_op_bval : Byte = b'\x17'

///|
pub let dgw2_tag_view_model_bval : Byte = b'\x19'

///|
pub let dgw2_tag_error_utf8 : Byte = b'\x1F'

///|
pub let bval_null : Byte = b'\x00'

///|
pub let bval_false : Byte = b'\x01'

///|
pub let bval_true : Byte = b'\x02'

///|
pub let bval_i32 : Byte = b'\x03'

///|
pub let bval_f64 : Byte = b'\x04'

///|
pub let bval_str_ref : Byte = b'\x05'

///|
pub let bval_inline_str : Byte = b'\x06'

///|
pub let bval_array : Byte = b'\x07'

///|
pub let bval_object : Byte = b'\x08'

///|
/// Frame-local deduplicated UTF-8 string table for `DGW2`.
pub struct Dgw2StringTable {
  strings : Array[String]
  index : Map[String, Int32]
}

///|
pub fn Dgw2StringTable::new() -> Dgw2StringTable {
  { strings: [], index: Map([]) }
}

///|
pub fn Dgw2StringTable::intern(self : Dgw2StringTable, s : String) -> Int32 {
  match self.index.get(s) {
    Some(i) => i
    None => {
      let idx = self.strings.length()
      self.strings.push(s)
      self.index[s] = idx
      idx
    }
  }
}

///|
pub fn Dgw2StringTable::is_empty(self : Dgw2StringTable) -> Bool {
  self.strings.is_empty()
}

///|
pub fn Dgw2StringTable::encode(self : Dgw2StringTable) -> Bytes {
  let w = Dgw2Writer::new()
  w.write_uvarint(self.strings.length())
  for s in self.strings {
    let utf8 = @utf8.encode(s)
    w.write_uvarint(utf8.length())
    w.write_bytes(utf8)
  }
  w.to_bytes()
}

///|
/// Little-endian binary writer for `DGW2` payloads.
pub struct Dgw2Writer {
  buf : Array[Byte]
}

///|
pub fn Dgw2Writer::new(capacity~ : Int32 = 128) -> Dgw2Writer {
  { buf: Array(capacity~) }
}

///|
pub fn Dgw2Writer::write_u8(self : Dgw2Writer, v : Byte) -> Unit {
  self.buf.push(v)
}

///|
pub fn Dgw2Writer::write_bytes(self : Dgw2Writer, data : Bytes) -> Unit {
  for b in data {
    self.buf.push(b)
  }
}

///|
pub fn Dgw2Writer::write_u16_le(self : Dgw2Writer, v : Int32) -> Unit {
  self.buf.push((v & 0xFF).to_byte())
  self.buf.push(((v >> 8) & 0xFF).to_byte())
}

///|
pub fn Dgw2Writer::write_i32_le(self : Dgw2Writer, v : Int32) -> Unit {
  self.buf.push((v & 0xFF).to_byte())
  self.buf.push(((v >> 8) & 0xFF).to_byte())
  self.buf.push(((v >> 16) & 0xFF).to_byte())
  self.buf.push(((v >> 24) & 0xFF).to_byte())
}

///|
pub fn Dgw2Writer::write_f64_le(self : Dgw2Writer, v : Double) -> Unit {
  let bits = v.reinterpret_as_uint64()
  for i in 0..<8 {
    self.buf.push(((bits >> (i * 8)) & 0xFFUL).to_byte())
  }
}

///|
pub fn Dgw2Writer::write_uvarint(self : Dgw2Writer, value : Int32) -> Unit {
  let mut v = value.reinterpret_as_uint()
  while v >= 0x80U {
    self.buf.push(((v & 0x7FU) | 0x80U).to_byte())
    v = v >> 7
  }
  self.buf.push(v.to_byte())
}

///|
pub fn Dgw2Writer::write_str_ref(
  self : Dgw2Writer,
  st : Dgw2StringTable,
  s : String,
) -> Unit {
  self.write_uvarint(st.intern(s))
}

///|
pub fn Dgw2Writer::write_bval(
  self : Dgw2Writer,
  st : Dgw2StringTable,
  val : Json,
) -> Unit {
  match val {
    Null => self.write_u8(bval_null)
    False => self.write_u8(bval_false)
    True => self.write_u8(bval_true)
    Number(n, ..) => {
      let i = n.to_int()
      if !n.is_nan() && !n.is_inf() && i.to_double() == n && n != -0.0 {
        self.write_u8(bval_i32)
        self.write_i32_le(i)
      } else {
        self.write_u8(bval_f64)
        self.write_f64_le(n)
      }
    }
    String(s) => {
      self.write_u8(bval_str_ref)
      self.write_str_ref(st, s)
    }
    Array(items) => {
      self.write_u8(bval_array)
      self.write_uvarint(items.length())
      for item in items {
        self.write_bval(st, item)
      }
    }
    Object(obj) => {
      self.write_u8(bval_object)
      self.write_uvarint(obj.length())
      for k, v in obj {
        self.write_str_ref(st, k)
        self.write_bval(st, v)
      }
    }
  }
}

///|
pub fn Dgw2Writer::to_bytes(self : Dgw2Writer) -> Bytes {
  Bytes::from_array(self.buf)
}

///|
/// Little-endian binary reader for `DGW2` payloads.
pub struct Dgw2Reader {
  data : Bytes
  mut pos : Int32
}

///|
pub fn Dgw2Reader::new(data : Bytes) -> Dgw2Reader {
  { data, pos: 0 }
}

///|
pub fn Dgw2Reader::remaining(self : Dgw2Reader) -> Int32 {
  self.data.length() - self.pos
}

///|
pub fn Dgw2Reader::read_u8(self : Dgw2Reader) -> Result[Byte, String] {
  if self.pos >= self.data.length() {
    return Err("DGW2 truncated u8")
  }
  let b = self.data[self.pos]
  self.pos += 1
  Ok(b)
}

///|
pub fn Dgw2Reader::read_u16_le(self : Dgw2Reader) -> Result[Int32, String] {
  if self.pos + 2 > self.data.length() {
    return Err("DGW2 truncated u16")
  }
  let v = self.data[self.pos].to_int() | (self.data[self.pos + 1].to_int() << 8)
  self.pos += 2
  Ok(v)
}

///|
pub fn Dgw2Reader::read_i32_le(self : Dgw2Reader) -> Result[Int32, String] {
  if self.pos + 4 > self.data.length() {
    return Err("DGW2 truncated i32")
  }
  let v = self.data[self.pos].to_int() |
    (self.data[self.pos + 1].to_int() << 8) |
    (self.data[self.pos + 2].to_int() << 16) |
    (self.data[self.pos + 3].to_int() << 24)
  self.pos += 4
  Ok(v)
}

///|
pub fn Dgw2Reader::read_f64_le(self : Dgw2Reader) -> Result[Double, String] {
  if self.pos + 8 > self.data.length() {
    return Err("DGW2 truncated f64")
  }
  let mut bits : UInt64 = 0UL
  for i in 0..<8 {
    bits = bits | (self.data[self.pos + i].to_int().to_uint64() << (i * 8))
  }
  self.pos += 8
  Ok(bits.reinterpret_as_double())
}

///|
pub fn Dgw2Reader::read_uvarint(self : Dgw2Reader) -> Result[Int32, String] {
  let mut result : UInt = 0U
  let mut shift = 0
  while true {
    if shift >= 35 {
      return Err("DGW2 uvarint overflow")
    }
    let b = match self.read_u8() {
      Ok(v) => v.to_int().reinterpret_as_uint()
      Err(e) => return Err(e)
    }
    result = result | ((b & 0x7FU) << shift)
    if (b & 0x80U) == 0U {
      let signed = result.reinterpret_as_int()
      if signed < 0 {
        return Err("DGW2 negative uvarint")
      }
      return Ok(signed)
    }
    shift += 7
  }
  Err("DGW2 uvarint overflow")
}

///|
pub fn Dgw2Reader::read_bytes(
  self : Dgw2Reader,
  len : Int32,
) -> Result[Bytes, String] {
  if len < 0 || self.pos + len > self.data.length() {
    return Err("DGW2 truncated bytes")
  }
  let out : Array[Byte] = Array(capacity=len)
  for i in 0..<len {
    out.push(self.data[self.pos + i])
  }
  self.pos += len
  Ok(Bytes::from_array(out))
}

///|
pub fn Dgw2Reader::read_str_ref(
  self : Dgw2Reader,
  strings : Array[String],
) -> Result[String, String] {
  let idx = match self.read_uvarint() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if idx < 0 || idx >= strings.length() {
    return Err("DGW2 string index out of bounds: \{idx}")
  }
  Ok(strings[idx])
}

///|
pub fn Dgw2Reader::read_bval(
  self : Dgw2Reader,
  strings : Array[String],
) -> Result[Json, String] {
  let tag = match self.read_u8() {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  if tag == bval_null {
    Ok(Json::null())
  } else if tag == bval_false {
    Ok(Json::boolean(false))
  } else if tag == bval_true {
    Ok(Json::boolean(true))
  } else if tag == bval_i32 {
    self.read_i32_le().map(v => Json::number(v.to_double()))
  } else if tag == bval_f64 {
    self.read_f64_le().map(n => Json::number(n))
  } else if tag == bval_str_ref {
    self.read_str_ref(strings).map(Json::string)
  } else if tag == bval_inline_str {
    let len = match self.read_uvarint() {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let raw = match self.read_bytes(len) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    decode_utf8_str(raw, "BVAL inline string").map(Json::string)
  } else if tag == bval_array {
    let count = match self.read_uvarint() {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let out : Array[Json] = Array(capacity=count)
    for _ in 0..<count {
      match self.read_bval(strings) {
        Ok(item) => out.push(item)
        Err(e) => return Err(e)
      }
    }
    Ok(Json::array(out))
  } else if tag == bval_object {
    let count = match self.read_uvarint() {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let obj : Map[String, Json] = Map([])
    for _ in 0..<count {
      let key = match self.read_str_ref(strings) {
        Ok(k) => k
        Err(e) => return Err(e)
      }
      let val = match self.read_bval(strings) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      obj[key] = val
    }
    Ok(Json::object(obj))
  } else {
    Err("DGW2 unknown BVAL tag: \{tag.to_int()}")
  }
}

///|
pub fn decode_dgw2_string_table(data : Bytes) -> Result[Array[String], String] {
  let r = Dgw2Reader::new(data)
  let count = match r.read_uvarint() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let out : Array[String] = Array(capacity=count)
  for _ in 0..<count {
    let len = match r.read_uvarint() {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let raw = match r.read_bytes(len) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    match decode_utf8_str(raw, "DGW2 string table") {
      Ok(s) => out.push(s)
      Err(e) => return Err(e)
    }
  }
  Ok(out)
}

///|
#derive(Eq, Debug)
pub(all) enum Dgw2SliceEntry {
  Value(String, Json)
  Screen(String, Bytes)
  Patch(String, Bytes)
}

///|
#derive(Eq, Debug)
pub(all) struct Dgw2StepFrame {
  ok : Bool
  error : String?
  rev : Int32
  changed : Bool
  pending_effects : Int32
  active_subscriptions : Int32
  changed_slices : Array[String]
  strings : Array[String]
  slices : Array[Dgw2SliceEntry]
  effects : Array[Json]
  sub_ops : Array[Json]
  cancelled_effects : Array[Int32]
  view_model : Json?
}

///|
fn write_dgw2_header(out : Array[Byte], kind : Byte, flags : Int32) -> Unit {
  out.push(b'D')
  out.push(b'G')
  out.push(b'W')
  out.push(b'2')
  out.push(dgw2_version)
  out.push(kind)
  write_u16_le(out, flags)
}

///|
pub fn encode_dgw2_error(message : String) -> Bytes {
  let out : Array[Byte] = []
  write_dgw2_header(out, dgw2_kind_error, 0)
  write_tlv_str(out, dgw2_tag_error_utf8, message)
  Bytes::from_array(out)
}

///|
/// Execute a host step and encode the reply as a zero-JSON `DGW2` binary frame
/// with a deduplicated frame-level UTF-8 string table and binary `UiScreen` /
/// `$values`+`$lists` patches when available.
pub fn[Model, Event] Core::host_step_binary_v2(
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
          return encode_dgw2_error(message)
        }
      }
    Resolve(id, result) => self.resolve(id, result)
    SetEnvironment(env) => self.set_env_json(env)
  }
  self.wire_only = prev_wire_only
  let st = Dgw2StringTable::new()
  let tlvs : Array[Byte] = Array(capacity=256)
  write_tlv_i32(tlvs, dgw2_tag_rev, step.rev)
  write_tlv_i32(tlvs, dgw2_tag_pending_effects, step.pending_effects)
  write_tlv_i32(tlvs, dgw2_tag_active_subs, step.active_subscriptions)
  for name in step.changed_slices {
    write_tlv_str(tlvs, dgw2_tag_changed_slice, name)
  }
  for key, _ in step.slices {
    let key_idx = st.intern(key)
    let typed_payload = match self.slice_state.get(key) {
      Some(s) =>
        match s.encode_dgw2 {
          Some(enc) => enc(st)
          None => None
        }
      None => None
    }
    match typed_payload {
      Some((tag, body)) => {
        let w = Dgw2Writer::new(capacity=body.length() + 8)
        w.write_uvarint(key_idx)
        w.write_bytes(body)
        write_tlv_bytes(tlvs, tag, w.to_bytes())
      }
      None => {
        let fallback_json = match step.slices.get(key) {
          Some(Null) =>
            match self.step_wire.get(key) {
              Some(wire) => @json.parse(wire) catch { _ => Json::null() }
              None => Json::null()
            }
          Some(v) => v
          None => Json::null()
        }
        let w = Dgw2Writer::new(capacity=64)
        w.write_uvarint(key_idx)
        w.write_bval(st, fallback_json)
        write_tlv_bytes(tlvs, dgw2_tag_slice_bin_value, w.to_bytes())
      }
    }
  }
  for eff in step.effects {
    let w = Dgw2Writer::new(capacity=64)
    w.write_bval(st, eff.to_json_value())
    write_tlv_bytes(tlvs, dgw2_tag_effect_bval, w.to_bytes())
  }
  for op in step.sub_ops {
    let w = Dgw2Writer::new(capacity=64)
    w.write_bval(st, op.to_json_value())
    write_tlv_bytes(tlvs, dgw2_tag_sub_op_bval, w.to_bytes())
  }
  for id in step.cancelled_effects {
    write_tlv_i32(tlvs, dgw2_tag_cancelled_effect, id)
  }
  if step.changed {
    let vm_json = if self.mirror {
      step.view_model
    } else {
      @json.parse(self.last_vm_str) catch { _ => Json::null() }
    }
    let w = Dgw2Writer::new(capacity=64)
    w.write_bval(st, vm_json)
    write_tlv_bytes(tlvs, dgw2_tag_view_model_bval, w.to_bytes())
  }
  let flags = dgw2_flag_ok | (if step.changed { dgw2_flag_changed } else { 0 })
  let out : Array[Byte] = Array(capacity=tlvs.length() + 64)
  write_dgw2_header(out, dgw2_kind_step, flags)
  if !st.is_empty() {
    write_tlv_bytes(out, dgw2_tag_string_table, st.encode())
  }
  for b in tlvs {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
pub fn decode_step_dgw2(frame : Bytes) -> Result[Dgw2StepFrame, String] {
  if frame.length() < 8 {
    return Err("DGW2 frame too short")
  }
  if frame[0] != b'D' ||
    frame[1] != b'G' ||
    frame[2] != b'W' ||
    frame[3] != b'2' {
    return Err("invalid DGW2 magic")
  }
  if frame[4] != dgw2_version {
    return Err("unsupported DGW2 version")
  }
  let kind = frame[5]
  let flags = read_u16_le(frame, 6)
  if kind == dgw2_kind_error {
    let mut err_msg = ""
    let mut pos = 8
    while pos < frame.length() {
      if pos + 5 > frame.length() {
        return Err("truncated DGW2 TLV header")
      }
      let tag = frame[pos]
      let len = read_i32_le(frame, pos + 1)
      let start = pos + 5
      if len < 0 || start + len > frame.length() {
        return Err("truncated DGW2 TLV payload")
      }
      if tag == dgw2_tag_error_utf8 {
        match decode_utf8_str(bytes_slice(frame, start, len), "DGW2 error") {
          Ok(s) => err_msg = s
          Err(e) => return Err(e)
        }
      }
      pos = start + len
    }
    return Ok({
      ok: false,
      error: Some(err_msg),
      rev: 0,
      changed: false,
      pending_effects: 0,
      active_subscriptions: 0,
      changed_slices: [],
      strings: [],
      slices: [],
      effects: [],
      sub_ops: [],
      cancelled_effects: [],
      view_model: None,
    })
  }
  if kind != dgw2_kind_step {
    return Err("unexpected DGW2 frame kind")
  }
  let ok = (flags & dgw2_flag_ok) != 0
  let changed = (flags & dgw2_flag_changed) != 0
  let mut rev = 0
  let mut pending_effects = 0
  let mut active_subscriptions = 0
  let changed_slices : Array[String] = []
  let mut strings : Array[String] = []
  let slices : Array[Dgw2SliceEntry] = []
  let effects : Array[Json] = []
  let sub_ops : Array[Json] = []
  let cancelled_effects : Array[Int32] = []
  let mut view_model : Json? = None
  let mut pos = 8
  while pos < frame.length() {
    if pos + 5 > frame.length() {
      return Err("truncated DGW2 TLV header")
    }
    let tag = frame[pos]
    let len = read_i32_le(frame, pos + 1)
    let start = pos + 5
    if len < 0 || start + len > frame.length() {
      return Err("truncated DGW2 TLV payload")
    }
    let payload = bytes_slice(frame, start, len)
    if tag == dgw2_tag_string_table {
      match decode_dgw2_string_table(payload) {
        Ok(tbl) => strings = tbl
        Err(e) => return Err(e)
      }
    } else if tag == dgw2_tag_rev {
      if len != 4 {
        return Err("invalid DGW2 TAG_REV length")
      }
      rev = read_i32_le(frame, start)
    } else if tag == dgw2_tag_pending_effects {
      if len != 4 {
        return Err("invalid DGW2 TAG_PENDING_EFFECTS length")
      }
      pending_effects = read_i32_le(frame, start)
    } else if tag == dgw2_tag_active_subs {
      if len != 4 {
        return Err("invalid DGW2 TAG_ACTIVE_SUBS length")
      }
      active_subscriptions = read_i32_le(frame, start)
    } else if tag == dgw2_tag_changed_slice {
      match decode_utf8_str(payload, "DGW2 changed_slice") {
        Ok(s) => changed_slices.push(s)
        Err(e) => return Err(e)
      }
    } else if tag == dgw2_tag_cancelled_effect {
      if len != 4 {
        return Err("invalid DGW2 TAG_CANCELLED_EFFECT length")
      }
      cancelled_effects.push(read_i32_le(frame, start))
    } else if tag == dgw2_tag_slice_bin_value {
      let r = Dgw2Reader::new(payload)
      let key = match r.read_str_ref(strings) {
        Ok(k) => k
        Err(e) => return Err(e)
      }
      let val = match r.read_bval(strings) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      slices.push(Value(key, val))
    } else if tag == dgw2_tag_slice_screen_bin {
      let r = Dgw2Reader::new(payload)
      let key = match r.read_str_ref(strings) {
        Ok(k) => k
        Err(e) => return Err(e)
      }
      match r.read_bytes(r.remaining()) {
        Ok(body) => slices.push(Screen(key, body))
        Err(e) => return Err(e)
      }
    } else if tag == dgw2_tag_slice_patch_bin {
      let r = Dgw2Reader::new(payload)
      let key = match r.read_str_ref(strings) {
        Ok(k) => k
        Err(e) => return Err(e)
      }
      match r.read_bytes(r.remaining()) {
        Ok(body) => slices.push(Patch(key, body))
        Err(e) => return Err(e)
      }
    } else if tag == dgw2_tag_effect_bval {
      let r = Dgw2Reader::new(payload)
      match r.read_bval(strings) {
        Ok(v) => effects.push(v)
        Err(e) => return Err(e)
      }
    } else if tag == dgw2_tag_sub_op_bval {
      let r = Dgw2Reader::new(payload)
      match r.read_bval(strings) {
        Ok(v) => sub_ops.push(v)
        Err(e) => return Err(e)
      }
    } else if tag == dgw2_tag_view_model_bval {
      let r = Dgw2Reader::new(payload)
      match r.read_bval(strings) {
        Ok(v) => view_model = Some(v)
        Err(e) => return Err(e)
      }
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
    strings,
    slices,
    effects,
    sub_ops,
    cancelled_effects,
    view_model,
  })
}
