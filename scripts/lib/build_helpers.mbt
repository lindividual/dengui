///|

///|
pub fn normalize_path(path : String) -> String {
  let mut p = path.trim().to_owned()
  while p.has_prefix("./") && p.length() > 2 {
    p = p[2:].to_owned()
  }
  while p.has_suffix("/") && p.length() > 1 {
    p = p[:p.length() - 1].to_owned()
  }
  if p == "" {
    "."
  } else {
    p
  }
}

///|
pub fn join_path(base : String, child : String) -> String {
  let c = normalize_path(child)
  if c.has_prefix("/") {
    return c
  }
  let b = normalize_path(base)
  if c == "." {
    return b
  }
  if b == "." {
    return c
  }
  if b == "/" {
    "/" + c
  } else {
    b + "/" + c
  }
}

///|
pub fn resolve_path(cwd : String, path : String) -> String {
  let trimmed = path.trim().to_owned()
  if trimmed == "" {
    return normalize_path(cwd)
  }
  if trimmed.has_prefix("/") {
    normalize_path(trimmed)
  } else {
    join_path(cwd, trimmed)
  }
}

///|
pub fn dir_name(path : String) -> String {
  let p = normalize_path(path)
  if p == "/" {
    return "/"
  }
  match p.rev_find("/") {
    Some(0) => "/"
    Some(idx) if idx > 0 => p[:idx].to_owned()
    _ => "."
  }
}

///|
pub fn base_name(path : String) -> String {
  let p = normalize_path(path)
  if p == "/" {
    return "/"
  }
  match p.rev_find("/") {
    Some(idx) => p[idx + 1:].to_owned()
    None => p
  }
}

///|
pub fn relative_subpath(root : String, child : String) -> String? {
  let r = normalize_path(root)
  let c = normalize_path(child)
  if r == c {
    return Some(".")
  }
  let prefix = if r == "/" { "/" } else { r + "/" }
  if c.has_prefix(prefix) {
    Some(c[prefix.length():].to_owned())
  } else {
    None
  }
}

///|
fn strip_line_comment(line : String) -> String {
  match line.find("//") {
    Some(idx) => line[:idx].to_owned()
    None => line
  }
}

///|
pub fn parse_moon_pkg_imports(pkg_text : String) -> Array[String] {
  let out : Array[String] = []
  let lines = pkg_text
    .split("\n")
    .map(v => strip_line_comment(v.to_owned()).trim().to_owned())
    .filter(v => !v.is_empty())
    .to_array()
  let mut attr = ""
  let mut body = ""
  let mut inside = false
  for i, raw in lines {
    let mut line = raw
    if !inside {
      if line.has_prefix("#cfg") || !attr.is_empty() {
        let prefix = if attr.is_empty() { line } else { attr + " " + line }
        if prefix.find("import") is Some(idx) {
          attr = prefix[:idx].trim().to_owned()
          line = prefix[idx:].to_owned()
        } else {
          attr = prefix
          continue
        }
      }
      guard line.has_prefix("import") && line.find("{") is Some(start) else {
        attr = ""
        continue
      }
      line = line[start + 1:].to_owned()
      inside = true
    }
    guard line.find("}") is Some(end) else {
      body += line + "\n"
      continue
    }
    body += line[:end].to_owned()
    let tail = line[end + 1:].trim()
    let for_test = tail.has_prefix("for") ||
      (
        tail.is_empty() &&
        i + 1 < lines.length() &&
        lines[i + 1].has_prefix("for")
      )
    if !for_test && !body.trim().is_empty() {
      if attr.is_empty() {
        for item in body.split(",") {
          let spec = item.trim()
          if !spec.is_empty() {
            out.push(spec.to_owned())
          }
        }
      } else {
        out.push(attr + "\nimport {" + body + "}")
      }
    }
    attr = ""
    body = ""
    inside = false
  }
  out
}

///|
pub fn render_ios_xcf_moon_pkg(
  imports : Array[String],
  target : String,
  sdk_path : String,
  min_flag : String,
  mbt_files : Array[String],
) -> String {
  let mut out = "import {\n"
  let conditional = []
  for imp in imports {
    let clean = imp.trim().to_owned()
    if clean != "" {
      if clean.has_prefix("#cfg") {
        conditional.push(clean)
      } else if clean.has_prefix("\"") {
        out = out + "  \{clean},\n"
      } else {
        out = out + "  \"\{clean}\",\n"
      }
    }
  }
  out = out + "}\n\n"
  for block in conditional {
    out += block + "\n\n"
  }
  out += "supported_targets = \"native\"\n"
  out = out + "pkgtype(kind: \"foreign_library\")\n\n"
  out = out + "options(\n"
  out = out + "  link: {\n"
  out = out + "    \"native\": {\n"
  out = out +
    "      \"cc-flags\": \"-target \{target} -isysroot \{sdk_path} \{min_flag}\",\n"
  out = out + "    },\n"
  out = out + "  },\n"
  out = out + "  targets: {\n"
  for tf in mbt_files {
    out = out + "    \"\{tf}\": [ \"native\" ],\n"
  }
  out = out + "  },\n"
  out = out + ")\n\n"
  out = out + "warnings = \"-unused_package\"\n"
  out
}

///|
pub fn parse_native_artifact_from_moon_log(log_text : String) -> String? {
  let mut path : String? = None
  for raw_line in log_text.split("\n") {
    let line = raw_line.trim().to_owned()
    if line == "" {
      continue
    }
    let parsed = @json.parse(line) catch { _ => continue }
    if string_field(parsed, "$message_type") == "artifact" &&
      string_field(parsed, "target_backend") == "native" {
      let candidate = string_field(parsed, "path")
      if candidate != "" {
        path = Some(candidate)
      }
    }
  }
  path
}

///|
/// Map an Android ABI name to its NDK Clang target triple.
pub fn android_abi_triple(abi : String) -> String? {
  match abi.trim().to_owned() {
    "arm64-v8a" => Some("aarch64-linux-android")
    "x86_64" => Some("x86_64-linux-android")
    "armeabi-v7a" => Some("armv7a-linux-androideabi")
    _ => None
  }
}

///|
pub fn parse_abi_list(raw : String) -> Array[String] {
  let out : Array[String] = []
  for part in raw.split(",") {
    let trimmed = part.trim().to_owned()
    if trimmed != "" {
      out.push(trimmed)
    }
  }
  if out.length() == 0 {
    out.push("arm64-v8a")
  }
  out
}
