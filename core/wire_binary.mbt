///|
/// Shared `DGW2` (Little-Endian) binary wire primitives, `ErrorReply`, and
/// `RowPageReply` framing. `StepReply` zero-JSON encoding lives in `core/wire_dgw2.mbt`.
const DGW_TAG_ROW_META : Byte = b'\x10'
const DGW_TAG_ROW_ITEM_JSON : Byte = b'\x11'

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
/// Encode a `DGW2` `ErrorReply` frame (used by `Core` and `bridge`).
pub fn encode_binary_error(message : String) -> Bytes {
  let out : Array[Byte] = []
  write_dgw2_header(out, dgw2_kind_error, 0)
  write_tlv_str(out, dgw2_tag_error_utf8, message)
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
fn check_dgw2_header(frame : Bytes) -> Result[(Byte, Int32), String] {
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
/// Read a bounded page from an on-demand row source and encode the reply as a
/// `DGW2` `RowPageReply` (or `ErrorReply`) binary frame.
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
      let flags = dgw2_flag_ok | (if has_next { dgw2_flag_changed } else { 0 })
      let out : Array[Byte] = Array(capacity=128)
      write_dgw2_header(out, dgw2_kind_row_page, flags)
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
/// Decode a `DGW2` `RowPageReply` or `ErrorReply` frame.
pub fn decode_row_page_binary(
  frame : Bytes,
) -> Result[BinaryRowPageFrame, String] {
  let (kind, flags) = match check_dgw2_header(frame) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  if kind == dgw2_kind_error {
    let mut err_msg = ""
    let mut pos = 8
    while pos < frame.length() {
      if pos + 5 > frame.length() {
        return Err("truncated DGW2 TLV header")
      }
      let tag = frame[pos]
      let len = read_i32_le(frame, pos + 1)
      if len < 0 || pos + 5 + len > frame.length() {
        return Err("truncated DGW2 TLV payload")
      }
      if tag == dgw2_tag_error_utf8 {
        match decode_utf8_str(bytes_slice(frame, pos + 5, len), "DGW2 error") {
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
  if kind != dgw2_kind_row_page {
    return Err("expected DGW2 RowPageReply or ErrorReply")
  }
  let ok = (flags & dgw2_flag_ok) != 0
  let mut rev = 0
  let mut generation = 0
  let mut offset = 0
  let mut total = 0
  let mut next_offset : Int32? = None
  let items : Array[Bytes] = []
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
