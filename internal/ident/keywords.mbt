///|
pub fn swift(ident : String) -> String {
  match ident {
    "associatedtype"
    | "class"
    | "deinit"
    | "enum"
    | "extension"
    | "fileprivate"
    | "func"
    | "import"
    | "init"
    | "inout"
    | "internal"
    | "let"
    | "open"
    | "operator"
    | "private"
    | "precedencegroup"
    | "protocol"
    | "public"
    | "rethrows"
    | "static"
    | "struct"
    | "subscript"
    | "typealias"
    | "var"
    | "break"
    | "case"
    | "continue"
    | "default"
    | "defer"
    | "do"
    | "else"
    | "fallthrough"
    | "for"
    | "guard"
    | "if"
    | "in"
    | "repeat"
    | "return"
    | "switch"
    | "where"
    | "while"
    | "as"
    | "Any"
    | "catch"
    | "false"
    | "is"
    | "nil"
    | "self"
    | "Self"
    | "super"
    | "throw"
    | "throws"
    | "true"
    | "try"
    | "Type"
    | "Protocol" => "`" + ident + "`"
    _ => ident
  }
}

///|
pub fn kotlin(ident : String) -> String {
  match ident {
    "as"
    | "break"
    | "class"
    | "continue"
    | "do"
    | "else"
    | "false"
    | "for"
    | "fun"
    | "if"
    | "in"
    | "interface"
    | "is"
    | "null"
    | "object"
    | "package"
    | "return"
    | "super"
    | "this"
    | "throw"
    | "true"
    | "try"
    | "typealias"
    | "typeof"
    | "val"
    | "var"
    | "when"
    | "while" => "`" + ident + "`"
    _ => ident
  }
}

///|
/// Escape a string for use inside a double-quoted source literal.
pub fn escape_string_body(s : String) -> String {
  let buf = StringBuilder()
  for ch in s {
    match ch {
      '\\' => buf.write_string("\\\\")
      '"' => buf.write_string("\\\"")
      '\n' => buf.write_string("\\n")
      '\r' => buf.write_string("\\r")
      '\t' => buf.write_string("\\t")
      _ => buf.write_char(ch)
    }
  }
  buf.to_string()
}
