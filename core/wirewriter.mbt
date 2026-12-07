///|
/// Streaming JSON writer for the hot wire encoders. Building a `Json`
/// object tree and then stringifying it allocates twice per value; the
/// frame and ops encoders run every commit, so they write bytes directly
/// instead. Output is semantically identical JSON — numbers render with
/// the same shortest round-trip formatting the stdlib uses — and tests
/// pin byte equality against the tree-based reference encoding.

///|
priv struct WireWriter {
  buf : StringBuilder
}

///|
fn WireWriter::new() -> WireWriter {
  { buf: StringBuilder(), }
}

///|
fn WireWriter::raw(self : WireWriter, s : String) -> Unit {
  self.buf.write_string(s)
}

///|
fn WireWriter::chr(self : WireWriter, c : Char) -> Unit {
  self.buf.write_char(c)
}

///|
fn hex_digit(n : Int32) -> Char {
  if n < 10 {
    Int32::unsafe_to_char('0'.to_int() + n)
  } else {
    Int32::unsafe_to_char('a'.to_int() + n - 10)
  }
}

///|
/// JSON string escaping matching the stdlib stringify: unicode passes
/// through raw, control characters below 0x20 escape as \u00XX except
/// the named shortcuts.
fn str_needs_json_escape(s : String) -> Bool {
  for c in s {
    let code = c.to_int()
    if c == '"' || c == '\\' || code < 0x20 {
      return true
    }
  }
  false
}

///|
fn WireWriter::json_string(self : WireWriter, s : String) -> Unit {
  self.buf.write_char('"')
  // Fast path: most wire strings need no escaping at all, and one bulk
  // write_string is dramatically cheaper than per-character builder
  // calls — profiling showed the escaping loop dominating encode time.
  if !str_needs_json_escape(s) {
    self.buf.write_string(s)
    self.buf.write_char('"')
    return
  }
  for c in s {
    let code = c.to_int()
    if c == '"' {
      self.buf.write_string("\\\"")
    } else if c == '\\' {
      self.buf.write_string("\\\\")
    } else if c == '\n' {
      self.buf.write_string("\\n")
    } else if c == '\r' {
      self.buf.write_string("\\r")
    } else if c == '\t' {
      self.buf.write_string("\\t")
    } else if code < 0x20 {
      self.buf.write_string("\\u00")
      self.buf.write_char(hex_digit(code / 16))
      self.buf.write_char(hex_digit(code % 16))
    } else {
      self.buf.write_char(c)
    }
  }
  self.buf.write_char('"')
}

///|
fn WireWriter::int(self : WireWriter, n : Int32) -> Unit {
  self.buf.write_string(n.to_string())
}

///|
fn WireWriter::double(self : WireWriter, n : Double) -> Unit {
  self.buf.write_string(n.to_string())
}

///|
fn WireWriter::boolean(self : WireWriter, b : Bool) -> Unit {
  self.buf.write_string(if b { "true" } else { "false" })
}

///|
fn WireWriter::finish(self : WireWriter) -> String {
  self.buf.to_string()
}
