///|
fn capture_id(dir : String) -> String {
  "org.dengui.capture.p\{@env.now()}" + preview_slug(@lib.base_name(dir))
}

///|
priv struct CaptureOptions {
  width : Int32
  height : Int32
  dark : Bool
  taps : Array[String]
  safe_area : Array[Double]
  font_scale : Double?
  reduce_motion : Bool
  locale : String
  rtl : Bool
}

///|
fn CaptureOptions::native_request(
  self : CaptureOptions,
  bundle? : String,
) -> Json {
  let fields : Map[String, Json] = {
    "width": Json(self.width),
    "height": Json(self.height),
    "dark": Json(self.dark),
    "taps": Json(self.taps),
    "locale": Json(self.locale),
    "rtl": Json(self.rtl),
    "reduce_motion": Json(self.reduce_motion),
  }
  if bundle is Some(id) {
    fields["bundle"] = Json(id)
  }
  if self.font_scale is Some(scale) {
    fields["font_scale"] = Json(scale)
  }
  Json::object(fields)
}

///|
fn capture_dimension(raw : String, fallback : Int32) -> Int32 raise {
  if raw == "" {
    return fallback
  }
  guard @json.parse(raw) is Number(n, ..) &&
    n >= 1 &&
    n <= 4096 &&
    n.to_int().to_double() == n else {
    fail("expected a logical window dimension from 1 to 4096")
  }
  n.to_int()
}

///|
fn capture_taps(raw : String) -> Array[String] raise {
  if raw == "" {
    return []
  }
  let taps : Array[String] = @json.from_json(@json.parse(raw))
  require(taps.all(id => id != ""), "expected nonempty control IDs")
  taps
}

///|
fn web_capture_report(dump : String) -> Json raise {
  guard dump.split("data-du-report=\"").nth(1) is Some(tail) &&
    tail.split("\"").next() is Some(encoded) else {
    fail("Chrome did not report a rendered screen")
  }
  @json.parse(@utf8.decode(@base64.decode(encoded)))
}

///|
priv struct CaptureSpec {
  target : String
  device : String
  options : CaptureOptions
}

///|
fn capture_spec(
  target : String,
  device~ : String = "",
  width~ : String = "",
  height~ : String = "",
  dark~ : Bool = false,
  taps~ : Array[String] = [],
  safe_area? : Json,
  font_scale~ : String = "",
  reduce_motion~ : Bool = false,
  locale~ : String = "",
  rtl~ : Bool = false,
) -> CaptureSpec raise {
  require(
    ["macos", "web", "ios", "android"].contains(target),
    "capture expects web, macos, ios or android",
  )
  let mobile = target == "ios" || target == "android"
  require(mobile || device == "", "--device-id is only for mobile capture")
  require(
    !mobile || (width == "" && height == ""),
    "mobile capture uses the simulator window size",
  )
  require(
    target != "android" || device == "" || emulator_serial(device),
    "capture requires an Android emulator serial",
  )
  require(taps.all(id => id != ""), "expected nonempty control IDs")
  require(
    target == "web" || safe_area is None,
    "safe_area requires a web capture",
  )
  require(
    target != "macos" || font_scale == "",
    "font_scale requires Web or mobile capture",
  )
  let w = capture_dimension(width, 940)
  let h = capture_dimension(height, 740)
  let edges = match safe_area {
    Some(value) => safe_insets(value)
    None => [0.0, 0.0, 0.0, 0.0]
  }
  require(
    edges[0] + edges[2] < h.to_double() && edges[1] + edges[3] < w.to_double(),
    "capture safe area leaves no content",
  )
  let size = if font_scale == "" {
    None
  } else {
    guard @json.parse(font_scale) is Number(n, ..) &&
      n > 0 &&
      (n * 16).is_finite() else {
      fail("expected a positive font scale")
    }
    require(
      !mobile || (n >= 0.5 && n <= 4),
      "mobile font scale must be between 0.5 and 4",
    )
    Some(n)
  }
  {
    target,
    device,
    options: {
      width: w,
      height: h,
      dark,
      taps,
      safe_area: edges,
      font_scale: size,
      reduce_motion,
      locale: if locale == "" {
        ""
      } else {
        checked_locale(locale)
      },
      rtl,
    },
  }
}

///|
#derive(Hash, Eq)
priv enum CaptureArtifact {
  WebDocument
  MacApp
  SimulatorApp
  EmulatorApk(String)
}

///|
async fn build_once(
  artifacts : Map[CaptureArtifact, String],
  key : CaptureArtifact,
  compile : async () -> String,
) -> String {
  if artifacts.get(key) is Some(value) {
    return value
  }
  let value = compile()
  artifacts[key] = value
  value
}

///|
priv struct CaptureRun {
  input : ProjectInput
  sdk : String
  root : String
  mobile_id : String
  artifacts : Map[CaptureArtifact, String]
}

///|
async fn CaptureRun::new(input : ProjectInput, sdk : String) -> CaptureRun {
  let root = @fs.realpath(@fs.tmpdir(prefix="dengui-capture"))
  { input, sdk, root, mobile_id: capture_id(root), artifacts: {}, }
}

///|
async fn CaptureRun::close(self : CaptureRun) -> Unit {
  @fs.remove(self.root, recursive=true, allow_missing=true)
}

///|
async fn CaptureRun::web(
  self : CaptureRun,
  build : AppBuild,
  dir : String,
  options : CaptureOptions,
) -> Json {
  let actions = escape_markup(Json(options.taps).stringify())
  let document = build_once(self.artifacts, WebDocument, () => {
    let script = @fs.read_text(self.sdk + "/hosts/web/capture.js")
    escape_markup(@fs.read_text(build.web(capture=script)))
  })
  let e = options.safe_area
  let (left, right) = if options.rtl { (e[3], e[1]) } else { (e[1], e[3]) }
  let css = "html:root{font-size:\{options.font_scale.unwrap_or(1.0) * 16}px;--du-safe-top:\{e[0]}px;--du-safe-left:\{left}px;--du-safe-bottom:\{e[2]}px;--du-safe-right:\{right}px}"
  let lang = if options.locale == "" {
    ""
  } else {
    " lang=\"\{options.locale}\""
  }
  let direction = if options.rtl { "rtl" } else { "ltr" }
  let html = escape_markup("<html\{lang} dir=\"\{direction}\">")
  let srcdoc = document
    .replace(old="&lt;html&gt;", new=html)
    .replace(
      old="&lt;/head&gt;",
      new="&lt;style&gt;" + css + "&lt;/style&gt;&lt;/head&gt;",
    )
  let frame =
    #|<!doctype html>
    #|<style>body{margin:0;overflow:hidden}iframe{border:none;display:block}</style>
    $|<iframe width="\{options.width}" height="\{options.height}" data-du-taps="\{actions}" srcdoc="\{srcdoc}"></iframe>
  @fs.write_text(dir + "/window.html", frame)
  let args = [
    "--headless",
    "--no-first-run",
    "--disable-background-networking",
    "--hide-scrollbars",
    "--force-device-scale-factor=1",
    "--log-level=3",
    "--user-data-dir=" + dir + "/browser",
    "--window-size=\{options.width},\{options.height}",
    "--screenshot=" + dir + "/view.png",
    "--dump-dom",
  ]
  if options.dark {
    args.push("--force-dark-mode")
  }
  if options.reduce_motion {
    args.push("--force-prefers-reduced-motion")
  }
  args.push("file://" + dir + "/window.html")
  let chrome = @env.get_env_var("CHROME_BIN").unwrap_or(
    if @fs.exists(
        "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
      ) {
      "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
    } else {
      "google-chrome"
    },
  )
  web_capture_report(run_cmd_checked(chrome, args, dir))
}

///|
fn capture_png_matches(
  png : Bytes,
  width : Double,
  height : Double,
  scale : Double,
) -> Bool {
  guard png.length() > 45 &&
    png.has_prefix(b"\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR") &&
    png.has_suffix(b"\x00\x00\x00\x00IEND\xae\x42\x60\x82") &&
    scale.is_finite() &&
    scale > 0.0 else {
    return false
  }
  fn matches(offset : Int32, logical : Double) -> Bool {
    let mut value = 0.0
    for i in offset..<(offset + 4) {
      value = value * 256.0 + png[i].to_int().to_double()
    }
    value > 0.0 && (value - logical * scale).abs() <= (scale / 2.0).max(0.5)
  }
  matches(16, width) && matches(20, height)
}

///|
#derive(FromJson)
priv struct ControlFrame {
  id : String
  x : Double
  y : Double
  width : Double
  height : Double
  enabled : Bool
}

///|
fn ControlFrame::within(self : ControlFrame, w : Double, h : Double) -> Bool {
  self.id != "" &&
  self.width > 0 &&
  self.height > 0 &&
  self.x >= -1 &&
  self.y >= -1 &&
  self.x + self.width <= w + 1 &&
  self.y + self.height <= h + 1
}

///|
priv struct Captured {
  png : Bytes
  fields : Map[String, Json]
  frames : Array[ControlFrame]
}

///|
async fn CaptureRun::render(self : CaptureRun, spec : CaptureSpec) -> Captured {
  let { target, device, options, } = spec
  let mobile = target == "ios" || target == "android"
  let dir = @fs.realpath(@fs.tmpdir(prefix="dengui-window"))
  defer @async.protect_from_cancel(() => {
    @fs.remove(dir, recursive=true, allow_missing=true)
  })
  let build : AppBuild = {
    root: self.input.root,
    project: if mobile {
      { ..self.input.project, id: self.mobile_id, }
    } else {
      self.input.project
    },
    sdk: self.sdk,
    out: self.root + "/" + target,
  }
  let report = if target == "ios" {
    build.capture_ios(self.artifacts, dir, device, options)
  } else if target == "android" {
    build.capture_android(self.artifacts, dir, device, options)
  } else if target == "web" {
    self.web(build, dir, options)
  } else {
    let app = build_once(self.artifacts, MacApp, () => {
      build.apple(mac=true, device=false, capture=true)
    })
    let log = run_cmd_checked(
      app + "/Contents/MacOS/DenguiApp",
      [options.native_request().stringify()],
      dir,
    )
    guard log.trim().split("\n").to_array().last() is Some(line) else {
      fail("missing macOS capture report")
    }
    @json.parse(line)
  }
  guard report
    is {
      "ok": true,
      "width": Number(w, ..),
      "height": Number(h, ..),
      "scale": Number(scale, ..),
      "activations": n,
      "dark": dark,
      "controls": items,
      "screen": String(screen),
      "sheet": sheet,
      "split": split,
      ..
    } &&
    screen != "" &&
    valid_presentation(sheet, split) &&
    w > 0.0 &&
    h > 0.0 &&
    (
      mobile ||
      (w == options.width.to_double() && h == options.height.to_double())
    ) &&
    report is Object(fields) else {
    if report is { "error": String(message), .. } {
      fail(target + " capture failed: " + message)
    }
    fail("invalid " + target + " capture metadata or viewport dimensions")
  }
  require(
    n == Json(options.taps.length()),
    "\{target} accepted \{n.stringify()} of \{options.taps.length()} requested actions",
  )
  require(
    dark == Json(options.dark),
    "\{target} rendered dark=\{dark.stringify()}, expected \{options.dark}",
  )
  spec.check_preferences(fields)
  if options.font_scale is Some(requested) {
    fields["requested_font_scale"] = Json(requested)
  }
  let frames : Array[ControlFrame] = @json.from_json(items)
  for frame in frames {
    require(frame.within(w, h), "invalid visible frame for " + frame.id)
  }
  let png = @fs.read_binary(dir + "/view.png")
  require(
    capture_png_matches(png, w, h, scale),
    "incomplete capture or inconsistent pixel dimensions",
  )
  fields["target"] = Json(target)
  { fields, png, frames, }
}

///|
fn CaptureSpec::check_preferences(
  self : CaptureSpec,
  fields : Map[String, Json],
) -> Unit raise {
  let { target, options, .. } = self
  let report = Json::object(fields)
  if options.locale != "" {
    guard fields.get("locale") is Some(String(tag)) &&
      tag.to_lower() == options.locale.to_lower() else {
      fail(
        "\{target} did not apply the requested language tag \{options.locale}",
      )
    }
  }
  if target == "web" || options.locale != "" || options.rtl {
    require(
      fields.get("rtl") == Some(Json(options.rtl)),
      "\{target} did not apply the requested layout direction",
    )
  }
  guard report
    is { "font_scale": Number(font, ..), "reduce_motion": reduced, .. } &&
    font.is_finite() &&
    font > 0 &&
    (reduced == true || reduced == false) &&
    (!options.reduce_motion || reduced == true) else {
    fail("\{target} did not apply the requested text size or motion settings")
  }
  if options.font_scale is Some(requested) {
    if target == "ios" {
      guard fields.get("dynamic_type") is Some(String(name)) && name != "" else {
        fail("missing iOS Dynamic Type category")
      }
    } else if target == "android" {
      require(
        (font - requested).abs() <= 0.001,
        "\{target} rendered font scale \{font}, expected \{requested}",
      )
    }
  }
  if target == "web" {
    guard report is { "safe_area": safe_area, .. } &&
      (font - options.font_scale.unwrap_or(1.0)).abs() <= 0.001 else {
      fail("missing safe area or incorrect browser text size")
    }
    let actual = safe_insets(safe_area)
    for i, inset in actual {
      require(
        (inset - options.safe_area[i]).abs() <= 0.05,
        "browser did not apply requested safe area",
      )
    }
  }
}

///|
fn valid_presentation(sheet : Json, split : Json) -> Bool {
  (sheet is Null && split == false) ||
  (sheet is String(id) && id.trim() != "" && (split == true || split == false))
}

///|
async fn run_capture(matches : @argparse.Matches) -> Unit {
  let target = opt_value(matches, "target")
  let spec = capture_spec(
    target,
    device=opt_value(matches, "device-id"),
    width=opt_value(matches, "width"),
    height=opt_value(matches, "height"),
    dark=flag_set(matches, "dark"),
    taps=capture_taps(opt_value(matches, "taps")),
    safe_area?=inset_argument(opt_value(matches, "safe-area")),
    font_scale=opt_value(matches, "font-scale"),
    reduce_motion=flag_set(matches, "reduce-motion"),
    locale=opt_value(matches, "locale"),
    rtl=flag_set(matches, "rtl"),
  )
  let dest = opt_value(matches, "out")
  require(
    dest == "" || dest.has_suffix(".png"),
    "capture output must end with .png",
  )
  let cwd = @env.current_dir().unwrap_or(".")
  let input = project_input(cwd, matches)
  defer @async.protect_from_cancel(() => input.close())
  let sdk = resolve_dengui_dir(cwd, opt_value(matches, "dengui-dir"))
  let run = CaptureRun::new(input, sdk)
  defer @async.protect_from_cancel(() => run.close())
  let result = run.render(spec)
  let fields = result.fields
  let file = if dest == "" {
    let theme = if spec.options.dark { "dark" } else { "light" }
    let w = fields["width"].stringify()
    let h = fields["height"].stringify()
    let tag = if spec.options.locale == "" {
      ""
    } else {
      "-" + spec.options.locale
    }
    let dir = if spec.options.rtl { "-rtl" } else { "" }
    let text = spec.options.font_scale
      .map(n => "-text-" + n.to_string())
      .unwrap_or("")
    let reduced = if spec.options.reduce_motion { "-reduced" } else { "" }
    input.output_root +
    "/captures/\{target}-\{w}x\{h}-\{theme}\{tag}\{dir}\{text}\{reduced}.png"
  } else {
    @lib.resolve_path(cwd, dest)
  }
  @fs.mkdir(parent_dir(file), recursive=true, allow_existing=true)
  let stage = file + ".dengui-new"
  @fs.write_binary(stage, result.png, create_mode=CreateNew)
  errdefer @fs.remove(stage, allow_missing=true)
  @fs.rename(stage, file, replace=true)
  fields["path"] = Json(file)
  println(Json::object(fields).stringify())
}
