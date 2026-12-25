///|
using @lib {require}

///|
fn opt_value(matches : @argparse.Matches, name : String) -> String {
  match matches.values.get(name) {
    Some(values) if values.length() > 0 => values[0]
    _ => ""
  }
}

///|
fn flag_set(matches : @argparse.Matches, name : String) -> Bool {
  matches.flags.get(name).unwrap_or(false)
}

///|
fn parent_dir(path : String) -> String {
  match path.rev_find("/") {
    Some(idx) if idx > 0 => path[:idx].to_owned()
    _ => ""
  }
}

///|
async fn write_or_check_output(
  path : String,
  content : String,
  check_only : Bool,
  tool_label~ : String = "codegen",
) -> Unit {
  if check_only {
    require(
      @fs.exists(path),
      "\{tool_label} drift: missing generated file \{path}",
    )
    let existing = @fs.read_text(path)
    require(
      existing == content,
      "\{tool_label} drift detected in \{path}; re-run dengui \{tool_label}",
    )
    println("ok (up to date): \{path}")
    return
  }
  let dir = parent_dir(path)
  if dir != "" {
    @fs.mkdir(dir, recursive=true, allow_existing=true)
  }
  @fs.write_text(path, content)
  println("wrote: \{path}")
}

///|
async fn run_codegen(matches : @argparse.Matches) -> Unit {
  let schema_path = opt_value(matches, "schema")
  require(schema_path != "", "missing schema path")
  let check_only = flag_set(matches, "check")
  let wire_v3_mode = flag_set(matches, "wire-v3")
  let protocol_mode = flag_set(matches, "protocol")
  let capabilities_mode = flag_set(matches, "capabilities")
  let slots_mode = flag_set(matches, "slots")
  let raw = @fs.read_text(schema_path)
  if wire_v3_mode {
    let schema = match @codegen.parse_wire_v3_schema(raw) {
      Ok(s) => s
      Err(e) => fail("wire_v3 schema error in \{schema_path}: \{e}")
    }
    let mbt_out = opt_value(matches, "mbt")
    let swift_out = opt_value(matches, "swift")
    let kt_out = opt_value(matches, "kotlin")
    let js_out = opt_value(matches, "js")
    require(
      mbt_out != "" || swift_out != "" || kt_out != "" || js_out != "",
      "specify at least one of --mbt, --swift, --kotlin, or --js with --wire-v3",
    )
    if mbt_out != "" {
      write_or_check_output(
        mbt_out,
        @codegen.emit_wire_v3_moonbit(schema),
        check_only,
      )
    }
    if swift_out != "" {
      write_or_check_output(
        swift_out,
        @codegen.emit_wire_v3_swift(schema),
        check_only,
      )
    }
    if kt_out != "" {
      let kt_pkg = opt_value(matches, "kotlin-package")
      let content = if kt_pkg != "" {
        @codegen.emit_wire_v3_kotlin(schema, package_name=kt_pkg)
      } else {
        @codegen.emit_wire_v3_kotlin(schema)
      }
      write_or_check_output(kt_out, content, check_only)
    }
    if js_out != "" {
      write_or_check_output(
        js_out,
        @codegen.emit_wire_v3_web(schema),
        check_only,
      )
    }
    return
  }
  if slots_mode {
    let schema = match @codegen.parse_schema(raw) {
      Ok(s) => s
      Err(e) => fail("slot schema error in \{schema_path}: \{e}")
    }
    require(
      schema.slot_view_models.length() > 0,
      "schema \{schema_path} has no slot_view_models",
    )
    let mbt_out = opt_value(matches, "mbt")
    let swift_out = opt_value(matches, "swift")
    let kt_out = opt_value(matches, "kotlin")
    let js_out = opt_value(matches, "js")
    let dts_out = opt_value(matches, "dts")
    require(
      mbt_out != "" ||
      swift_out != "" ||
      kt_out != "" ||
      js_out != "" ||
      dts_out != "",
      "specify at least one of --mbt, --swift, --kotlin, --js, or --dts with --slots",
    )
    if mbt_out != "" {
      write_or_check_output(
        mbt_out,
        @codegen.emit_slots_moonbit(schema),
        check_only,
      )
    }
    if swift_out != "" {
      write_or_check_output(
        swift_out,
        @codegen.emit_slots_swift(schema),
        check_only,
      )
    }
    if kt_out != "" {
      let kt_pkg = opt_value(matches, "kotlin-package")
      let content = if kt_pkg != "" {
        @codegen.emit_slots_kotlin(schema, package_name=kt_pkg)
      } else {
        @codegen.emit_slots_kotlin(schema)
      }
      write_or_check_output(kt_out, content, check_only)
    }
    if js_out != "" {
      write_or_check_output(js_out, @codegen.emit_slots_js(schema), check_only)
    }
    if dts_out != "" {
      write_or_check_output(
        dts_out,
        @codegen.emit_slots_dts(schema),
        check_only,
      )
    }
    return
  }
  if capabilities_mode {
    let schema = match @codegen.parse_capability_schema(raw) {
      Ok(s) => s
      Err(e) => fail("capability schema error in \{schema_path}: \{e}")
    }
    let mbt_out = opt_value(matches, "mbt")
    let swift_out = opt_value(matches, "swift")
    let kt_out = opt_value(matches, "kotlin")
    let ts_out = opt_value(matches, "ts")
    require(
      mbt_out != "" || swift_out != "" || kt_out != "" || ts_out != "",
      "specify at least one of --mbt, --swift, --kotlin, or --ts with --capabilities",
    )
    if mbt_out != "" {
      write_or_check_output(
        mbt_out,
        @codegen.emit_capabilities_moonbit(schema),
        check_only,
      )
    }
    if swift_out != "" {
      write_or_check_output(
        swift_out,
        @codegen.emit_capabilities_swift(schema),
        check_only,
      )
    }
    if kt_out != "" {
      let kt_pkg = opt_value(matches, "kotlin-package")
      let content = if kt_pkg != "" {
        @codegen.emit_capabilities_kotlin(schema, package_name=kt_pkg)
      } else {
        @codegen.emit_capabilities_kotlin(schema)
      }
      write_or_check_output(kt_out, content, check_only)
    }
    if ts_out != "" {
      write_or_check_output(
        ts_out,
        @codegen.emit_capabilities_ts(schema),
        check_only,
      )
    }
    return
  }
  if protocol_mode {
    let schema = match @codegen.parse_protocol_schema(raw) {
      Ok(s) => s
      Err(e) => fail("protocol schema error in \{schema_path}: \{e}")
    }
    let swift_out = opt_value(matches, "swift")
    let kt_out = opt_value(matches, "kotlin")
    let js_out = opt_value(matches, "js")
    let dts_out = opt_value(matches, "dts")
    require(
      swift_out != "" || kt_out != "" || js_out != "" || dts_out != "",
      "specify at least one of --swift, --kotlin, --js, or --dts with --protocol",
    )
    if swift_out != "" {
      write_or_check_output(
        swift_out,
        @codegen.emit_protocol_swift(schema),
        check_only,
      )
    }
    if kt_out != "" {
      let kt_pkg = opt_value(matches, "kotlin-package")
      let content = if kt_pkg != "" {
        @codegen.emit_protocol_kotlin(schema, package_name=kt_pkg)
      } else {
        @codegen.emit_protocol_kotlin(schema)
      }
      write_or_check_output(kt_out, content, check_only)
    }
    if js_out != "" {
      write_or_check_output(
        js_out,
        @codegen.emit_protocol_js(schema),
        check_only,
      )
    }
    if dts_out != "" {
      write_or_check_output(
        dts_out,
        @codegen.emit_protocol_dts(schema),
        check_only,
      )
    }
    return
  }
  fail("specify one of --protocol, --capabilities, or --slots")
}

///|
async fn emit_if(
  matches : @argparse.Matches,
  key : String,
  check_only : Bool,
  tool_label~ : String = "codegen",
  render : () -> String,
) -> Unit {
  let out = opt_value(matches, key)
  if out != "" {
    write_or_check_output(out, render(), check_only, tool_label~)
  }
}

///|
async fn run_tokens(matches : @argparse.Matches) -> Unit {
  let tokens_path = opt_value(matches, "tokens")
  require(tokens_path != "", "missing tokens.json path")
  let check_only = flag_set(matches, "check")
  let audit_only = flag_set(matches, "audit-only")
  let raw = @fs.read_text(tokens_path)
  let spec = match @tokens.parse_tokens(raw) {
    Ok(s) => s
    Err(e) => fail("tokens error in \{tokens_path}: \{e}")
  }
  let warnings = @tokens.audit_token_warnings(spec)
  match @tokens.audit_tokens(spec) {
    Ok(results) => {
      if results.length() > 0 {
        println("audit ok: \{results.length()} contrast checks passed")
      }
      for w in warnings {
        println("contrast warning: \{w}")
      }
    }
    Err(errs) => {
      for err in errs {
        println("contrast error: \{err}")
      }
      for w in warnings {
        println("contrast warning: \{w}")
      }
      fail(
        "contrast audit failed for \{tokens_path} (\{errs.length()} error(s))",
      )
    }
  }
  if audit_only {
    return
  }
  let css_out = opt_value(matches, "css")
  let swift_out = opt_value(matches, "swift")
  let kt_out = opt_value(matches, "kotlin")
  let ts_out = opt_value(matches, "ts")
  let mbt_out = opt_value(matches, "mbt")
  require(
    css_out != "" ||
    swift_out != "" ||
    kt_out != "" ||
    ts_out != "" ||
    mbt_out != "",
    "specify at least one of --css, --swift, --kotlin, --ts, or --mbt (or --audit-only)",
  )
  let kt_pkg = opt_value(matches, "kotlin-package")
  emit_if(matches, "css", check_only, tool_label="tokens", () => {
    @tokens.emit_css(spec)
  })
  emit_if(matches, "swift", check_only, tool_label="tokens", () => {
    @tokens.emit_swift(spec)
  })
  emit_if(matches, "kotlin", check_only, tool_label="tokens", () => {
    if kt_pkg != "" {
      @tokens.emit_kotlin(spec, package_name=kt_pkg)
    } else {
      @tokens.emit_kotlin(spec)
    }
  })
  emit_if(matches, "ts", check_only, tool_label="tokens", () => {
    @tokens.emit_ts(spec)
  })
  emit_if(matches, "mbt", check_only, tool_label="tokens", () => {
    @tokens.emit_moonbit(spec)
  })
}

///|
async fn run_i18n(matches : @argparse.Matches) -> Unit {
  let strings_path = opt_value(matches, "strings")
  require(strings_path != "", "missing strings.json path")
  let check_only = flag_set(matches, "check")
  let audit_only = flag_set(matches, "audit-only")
  let raw = @fs.read_text(strings_path)
  let spec = match @i18n.parse_strings(raw) {
    Ok(s) => s
    Err(e) => fail("i18n error in \{strings_path}: \{e}")
  }
  match @i18n.audit_strings(spec) {
    Ok(summary) =>
      println(
        "audit ok: \{summary.entry_count} keys x \{summary.locale_count} locales passed",
      )
    Err(errs) => {
      for err in errs {
        println("i18n error: \{err}")
      }
      fail("i18n audit failed for \{strings_path} (\{errs.length()} error(s))")
    }
  }
  if audit_only {
    return
  }
  let apple_lproj_out = opt_value(matches, "apple-lproj")
  let xcstrings_out = opt_value(matches, "xcstrings")
  let swift_out = opt_value(matches, "swift")
  let android_res_out = opt_value(matches, "android-res")
  let kt_out = opt_value(matches, "kotlin")
  let mbt_out = opt_value(matches, "mbt")
  let ts_out = opt_value(matches, "ts")
  require(
    apple_lproj_out != "" ||
    xcstrings_out != "" ||
    swift_out != "" ||
    android_res_out != "" ||
    kt_out != "" ||
    mbt_out != "" ||
    ts_out != "",
    "specify at least one of --apple-lproj, --xcstrings, --swift, --android-res, --kotlin, --mbt, or --ts (or --audit-only)",
  )
  if apple_lproj_out != "" {
    for pair in @i18n.emit_apple_lproj(spec) {
      let path = @lib.join_path(
        apple_lproj_out,
        "\{pair.0}.lproj/Localizable.strings",
      )
      write_or_check_output(path, pair.1, check_only, tool_label="i18n")
    }
  }
  emit_if(matches, "xcstrings", check_only, tool_label="i18n", () => {
    @i18n.emit_xcstrings(spec)
  })
  emit_if(matches, "swift", check_only, tool_label="i18n", () => {
    @i18n.emit_swift(spec)
  })
  if android_res_out != "" {
    for pair in @i18n.emit_android_res(spec) {
      let path = @lib.join_path(android_res_out, "\{pair.0}/strings.xml")
      write_or_check_output(path, pair.1, check_only, tool_label="i18n")
    }
  }
  let kt_pkg = opt_value(matches, "kotlin-package")
  let android_pkg = opt_value(matches, "android-package")
  emit_if(matches, "kotlin", check_only, tool_label="i18n", () => {
    match (kt_pkg, android_pkg) {
      ("", "") => @i18n.emit_kotlin(spec)
      ("", ap) => @i18n.emit_kotlin(spec, android_package=ap)
      (kp, "") => @i18n.emit_kotlin(spec, package_name=kp)
      (kp, ap) => @i18n.emit_kotlin(spec, package_name=kp, android_package=ap)
    }
  })
  emit_if(matches, "mbt", check_only, tool_label="i18n", () => {
    @i18n.emit_moonbit(spec)
  })
  emit_if(matches, "ts", check_only, tool_label="i18n", () => {
    @i18n.emit_ts(spec)
  })
}

///|
async fn run_script(
  root : String,
  script_rel : String,
  args : Array[String],
) -> Unit {
  let full = root + "/" + script_rel
  require(@fs.exists(full), "missing build script: \{full}")
  let res = @process.run(full, args, cwd=root, stdout=Inherit, stderr=Inherit, accepted_exit_code=fn(
    _,
  ) {
    true
  })
  if res.exit_code != 0 {
    @env.exit(res.exit_code)
  }
}

///|
async fn run_build(matches : @argparse.Matches) -> Unit {
  let root = @env.current_dir().unwrap_or(".")
  let target = opt_value(matches, "target")
  let core = opt_value(matches, "core")
  let entry = opt_value(matches, "entry")
  let out = opt_value(matches, "out")
  let dengui_dir = opt_value(matches, "dengui-dir")
  let app = opt_value(matches, "app")
  let device = flag_set(matches, "device")
  let has_external_flags = core != "" || out != "" || dengui_dir != ""
  if opt_value(matches, "source") != "" ||
    opt_value(matches, "project") != "" ||
    (
      ["web", "macos", "ios", "android"].contains(target) &&
      @fs.exists(root + "/dengui.json")
    ) {
    run_project_build(root, matches)
    return
  }
  require(
    !flag_set(matches, "benchmark"),
    "--benchmark requires an Android UI project or source",
  )
  require(
    !flag_set(matches, "minify"),
    "--minify requires a Web UI project or source",
  )
  match target {
    "macos" => {
      let args : Array[String] = if entry != "" { [entry] } else { [] }
      run_script(root, "hosts/macos/build.sh", args)
    }
    "web" => {
      let args : Array[String] = if entry != "" { [entry] } else { [] }
      run_script(root, "hosts/web/build.sh", args)
    }
    "android" => {
      let args : Array[String] = if entry != "" {
        ["--entry", entry]
      } else {
        []
      }
      run_script(root, "hosts/android/build.sh", args)
    }
    "android-ndk" => run_build_android_ndk(root, matches)
    "ios" =>
      match app {
        "chat" => run_script(root, "hosts/ios/build-chat-sim.sh", [])
        _ => run_script(root, "hosts/ios/build-sim.sh", [])
      }
    "ios-sim" =>
      if !has_external_flags && entry == "" && is_dengui_root(root) {
        match app {
          "chat" => run_script(root, "hosts/ios/build-chat-sim.sh", [])
          _ => run_script(root, "hosts/ios/build-sim.sh", [])
        }
      } else {
        run_build_xcframework(root, matches, false)
      }
    "xcframework" => run_build_xcframework(root, matches, device)
    other =>
      fail(
        "unsupported build target '\{other}' (use macos|ios|ios-sim|xcframework|web|android|android-ndk)",
      )
  }
}

///|
async fn run_new(matches : @argparse.Matches) -> Unit {
  new_project(matches)
}

///|
fn parse_pos_int32(s : String) -> Int32? {
  if s == "" {
    return None
  }
  let mut acc : Int32 = 0
  for ch in s {
    if ch < '0' || ch > '9' {
      return None
    }
    acc = acc * 10 + (ch.to_int() - '0'.to_int())
  }
  Some(acc)
}

///|
async fn capture_platform_screenshot(
  root : String,
  platform : String,
  out_path : String,
) -> Unit {
  let dir = parent_dir(out_path)
  if dir != "" {
    @fs.mkdir(dir, recursive=true, allow_existing=true)
  }
  match platform {
    "ios" =>
      @lib.run_ok(
        "xcrun",
        ["simctl", "io", "booted", "screenshot", out_path],
        root,
      )
    "android" => {
      let adb = @lib.choose_adb()
      @lib.run_ok(
        "sh",
        ["-c", "\"$1\" exec-out screencap -p > \"$2\"", "sh", adb, out_path],
        root,
      )
    }
    other => fail("unsupported drive platform '\{other}' (use ios|android)")
  }
  println("captured: \{out_path}")
}

///|
async fn run_drive(matches : @argparse.Matches) -> Unit {
  let root = @env.current_dir().unwrap_or(".")
  let port_raw = opt_value(matches, "port")
  let script_path = opt_value(matches, "script")
  let out_dir = opt_value(matches, "out")
  let platform_raw = opt_value(matches, "platform")
  let platform = if platform_raw == "" { "ios" } else { platform_raw }
  require(script_path != "", "--script <flow.json> is required")
  guard parse_pos_int32(port_raw) is Some(port) && port > 0 else {
    fail("valid numeric --port is required")
  }
  let raw = @fs.read_text(script_path)
  let parsed = @json.parse(raw) catch {
    err => fail("invalid JSON in \{script_path}: \{err}")
  }
  guard parsed is Array(steps) else {
    fail("drive script must be a JSON array of step objects")
  }
  let client = @lib.connect_agent(port)
  defer client.close()
  let pong = client.cmd({ "cmd": "ping" })
  require(@lib.bool_field(pong, "pong"), "debug server ping failed")

  for i, step in steps {
    let op = @lib.string_field(step, "op")
    match op {
      "dispatch" => {
        let ev = @lib.field(step, "event")
        require(!(ev is Null), "step \{i} dispatch missing event")
        ignore(client.cmd({ "cmd": "dispatch", "event": ev }))
      }
      "wait_for" => {
        let req : Map[String, Json] = {
          "cmd": Json::string("wait_for"),
          "path": Json::string(@lib.string_field(step, "path")),
        }
        let eq_val = @lib.field(step, "equals")
        if !(eq_val is Null) {
          req["equals"] = eq_val
        }
        let timeout_n = @lib.num_field(step, "timeout_ms")
        if timeout_n > 0.0 {
          req["timeout_ms"] = Json::number(timeout_n)
        }
        let res = client.cmd(Json::object(req))
        require(
          @lib.bool_field(res, "matched"),
          "step \{i} wait_for did not match: \{res.stringify()}",
        )
      }
      "wait_settle" => {
        let req : Map[String, Json] = { "cmd": Json::string("wait_settle") }
        let timeout_n = @lib.num_field(step, "timeout_ms")
        if timeout_n > 0.0 {
          req["timeout_ms"] = Json::number(timeout_n)
        }
        ignore(client.cmd(Json::object(req)))
      }
      "sleep" => {
        let ms_f = @lib.num_field(step, "ms")
        let ms : Int32 = if ms_f > 0.0 { ms_f.to_int() } else { 200 }
        @async.sleep(ms)
      }
      "screenshot" => {
        let name = @lib.string_field(step, "name")
        require(name != "", "step \{i} screenshot missing name")
        let dest = if out_dir != "" { out_dir + "/" + name } else { name }
        capture_platform_screenshot(root, platform, dest)
      }
      other => fail("unknown drive op '\{other}' at step \{i}")
    }
  }
}

///|
async fn run_smoke(matches : @argparse.Matches) -> Unit {
  let root = @env.current_dir().unwrap_or(".")
  let args : Array[String] = [
    "run", "-q", "--target", "native", "scripts/cmd/agent_smoke",
  ]
  let binary = opt_value(matches, "binary")
  let port = opt_value(matches, "port")
  if binary != "" {
    args.push("--binary")
    args.push(binary)
  }
  if port != "" {
    args.push("--port")
    args.push(port)
  }
  let res = @process.run(
    "moon",
    args,
    cwd=root,
    stdout=Inherit,
    stderr=Inherit,
    accepted_exit_code=fn(_) { true },
  )
  if res.exit_code != 0 {
    @env.exit(res.exit_code)
  }
}

///|
async fn main {
  let codegen_cmd = @argparse.Command(
    "codegen",
    flags=[
      @argparse.FlagArg("check", long="check"),
      @argparse.FlagArg("wire-v3", long="wire-v3"),
      @argparse.FlagArg("protocol", long="protocol"),
      @argparse.FlagArg("capabilities", long="capabilities"),
      @argparse.FlagArg("slots", long="slots"),
    ],
    options=[
      @argparse.OptionArg("swift", long="swift"),
      @argparse.OptionArg("ts", long="ts"),
      @argparse.OptionArg("js", long="js"),
      @argparse.OptionArg("dts", long="dts"),
      @argparse.OptionArg("mbt", long="mbt"),
      @argparse.OptionArg("kotlin", long="kotlin"),
      @argparse.OptionArg("kotlin-package", long="kotlin-package"),
    ],
    positionals=[@argparse.PositionArg("schema")],
    about="Generate cross-host protocol, wire-v3, capability, or slot bindings (--wire-v3|--protocol|--capabilities|--slots)",
    arg_required_else_help=true,
  )
  let build_cmd = @argparse.Command(
    "build",
    flags=[
      @argparse.FlagArg("device", long="device"),
      @argparse.FlagArg("release", long="release"),
      @argparse.FlagArg(
        "minify",
        long="minify",
        about="Minify Web modules and CSS with a local esbuild (DENGUI_ESBUILD or PATH)",
      ),
      @argparse.FlagArg(
        "benchmark",
        long="benchmark",
        about="Installable Android measurement build with release settings and local test signing",
      ),
    ],
    options=[
      @argparse.OptionArg(
        "project",
        long="project",
        about="Build a standalone app containing dengui.json",
      ),
      @argparse.OptionArg(
        "source",
        long="source",
        about="Build a single .mbt file exporting runtime()",
      ),
      @argparse.OptionArg("core", long="core"),
      @argparse.OptionArg("entry", long="entry"),
      @argparse.OptionArg("out", long="out"),
      @argparse.OptionArg("dengui-dir", long="dengui-dir"),
      @argparse.OptionArg("app", long="app"),
      @argparse.OptionArg("abi", long="abi"),
    ],
    positionals=[@argparse.PositionArg("target")],
    about="Build macos, ios, ios-sim, xcframework, web, android, or android-ndk target",
    arg_required_else_help=true,
  )
  let link_cmd = @argparse.Command(
    "link",
    options=[
      @argparse.OptionArg("project", long="project"),
      @argparse.OptionArg("dengui-dir", long="dengui-dir"),
    ],
    about="Connect a cloned UI project to this local SDK with a new moon.work",
  )
  let inspect_cmd = @argparse.Command(
    "inspect",
    flags=[
      @argparse.FlagArg("reduce-motion", long="reduce-motion"),
      @argparse.FlagArg(
        "stdio",
        long="stdio",
        about="Keep one headless session alive. Read and write a JSON object per line",
      ),
      @argparse.FlagArg(
        "explore",
        long="explore",
        about="Explore reachable states headlessly and audit layout and contrast",
      ),
    ],
    options=[
      @argparse.OptionArg("project", long="project"),
      @argparse.OptionArg(
        "source",
        long="source",
        about="Inspect a single .mbt file exporting runtime()",
      ),
      @argparse.OptionArg("dengui-dir", long="dengui-dir"),
      @argparse.OptionArg(
        "strings",
        long="strings",
        about="Path to a strings.json catalog to resolve UiText::Key labels",
      ),
      @argparse.OptionArg(
        "commands",
        long="commands",
        about="JSON command or array, e.g. [{\"cmd\":\"content\"}]",
      ),
      @argparse.OptionArg(
        "script",
        long="script",
        about="Path to a JSON command or array",
      ),
      @argparse.OptionArg("width", long="width"),
      @argparse.OptionArg("height", long="height"),
      @argparse.OptionArg(
        "safe-area",
        long="safe-area",
        about="Insets in logical units: top,leading,bottom,trailing",
      ),
      @argparse.OptionArg("font-scale", long="font-scale"),
      @argparse.OptionArg(
        "locale",
        long="locale",
        about="Language tag for the viewport",
      ),
      @argparse.OptionArg(
        "color-scheme",
        long="color-scheme",
        about="Viewport color scheme (light or dark)",
      ),
    ],
    about="Run a local UI project headlessly. Inspect reachable controls, content and layout or replay guarded actions.",
  )
  let capture_cmd = @argparse.Command(
    "capture",
    flags=[
      @argparse.FlagArg("dark", long="dark"),
      @argparse.FlagArg(
        "rtl",
        long="rtl",
        about="Use right-to-left layout in this capture",
      ),
      @argparse.FlagArg(
        "reduce-motion",
        long="reduce-motion",
        about="Request reduced motion in the captured application",
      ),
    ],
    options=[
      @argparse.OptionArg("project", long="project"),
      @argparse.OptionArg("source", long="source"),
      @argparse.OptionArg("dengui-dir", long="dengui-dir"),
      @argparse.OptionArg("out", long="out", about="PNG destination"),
      @argparse.OptionArg(
        "locale",
        long="locale",
        about="Language tag for this capture",
      ),
      @argparse.OptionArg(
        "safe-area",
        long="safe-area",
        about="Web insets top,leading,bottom,trailing",
      ),
      @argparse.OptionArg(
        "font-scale",
        long="font-scale",
        about="Web or mobile text scale (nearest Dynamic Type size on iOS)",
      ),
      @argparse.OptionArg(
        "device-id",
        long="device-id",
        about="Booted iOS simulator UDID or Android emulator serial",
      ),
      @argparse.OptionArg("width", long="width"),
      @argparse.OptionArg("height", long="height"),
      @argparse.OptionArg(
        "taps",
        long="taps",
        about="JSON array of visible control IDs",
      ),
    ],
    positionals=[@argparse.PositionArg("target")],
    about="Capture web, macos, ios simulator or android emulator and report visible control frames",
    arg_required_else_help=true,
  )
  let verify_cmd = @argparse.Command(
    "verify",
    flags=[
      @argparse.FlagArg(
        "keep-going",
        long="keep-going",
        about="Record renderer failures and continue checking independent windows",
      ),
    ],
    options=[
      @argparse.OptionArg("project", long="project"),
      @argparse.OptionArg("source", long="source"),
      @argparse.OptionArg("dengui-dir", long="dengui-dir"),
      @argparse.OptionArg(
        "matrix",
        long="matrix",
        about="JSON window cases and shared expectations",
      ),
      @argparse.OptionArg(
        "only",
        long="only",
        about="Run these comma-separated case names in matrix order",
      ),
      @argparse.OptionArg(
        "out",
        long="out",
        about="New directory for the report and PNGs",
      ),
    ],
    about="Verify the same controls and layout across rendered windows",
    arg_required_else_help=true,
  )
  let drive_cmd = @argparse.Command(
    "drive",
    options=[
      @argparse.OptionArg("port", long="port"),
      @argparse.OptionArg("script", long="script"),
      @argparse.OptionArg("out", long="out"),
      @argparse.OptionArg("platform", long="platform"),
    ],
    about="Drive a running DebugServer with JSON steps and capture iOS/Android screenshots",
  )
  let new_cmd = @argparse.Command(
    "new",
    flags=[
      @argparse.FlagArg(
        "ui",
        long="ui",
        about="Create a standalone MoonBit app with the shared UI hosts",
      ),
      @argparse.FlagArg(
        "v3",
        long="v3",
        about="Create a Dengui V3 pure-functional Wire v3 app",
      ),
    ],
    options=[
      @argparse.OptionArg("name", long="name"),
      @argparse.OptionArg("id", long="id"),
      @argparse.OptionArg(
        "source",
        long="source",
        about="Create a UI project from a single .mbt client",
      ),
      @argparse.OptionArg("dengui-dir", long="dengui-dir"),
    ],
    positionals=[@argparse.PositionArg("dir")],
    about="Scaffold a new dengui v2 MoonBit app with shared native/JS foreign entry",
    arg_required_else_help=true,
  )
  let smoke_cmd = @argparse.Command(
    "smoke",
    options=[
      @argparse.OptionArg("binary", long="binary"),
      @argparse.OptionArg("port", long="port"),
    ],
    about="Run end-to-end loopback debug smoke test",
  )
  let tokens_cmd = @argparse.Command(
    "tokens",
    flags=[
      @argparse.FlagArg("check", long="check"),
      @argparse.FlagArg("audit-only", long="audit-only"),
    ],
    options=[
      @argparse.OptionArg("css", long="css"),
      @argparse.OptionArg("swift", long="swift"),
      @argparse.OptionArg("kotlin", long="kotlin"),
      @argparse.OptionArg("kotlin-package", long="kotlin-package"),
      @argparse.OptionArg("ts", long="ts"),
      @argparse.OptionArg("mbt", long="mbt"),
    ],
    positionals=[@argparse.PositionArg("tokens")],
    about="Audit WCAG contrast and emit CSS, SwiftUI, Compose Kotlin, TypeScript, and MoonBit design tokens",
    arg_required_else_help=true,
  )
  let i18n_cmd = @argparse.Command(
    "i18n",
    flags=[
      @argparse.FlagArg("check", long="check"),
      @argparse.FlagArg("audit-only", long="audit-only"),
    ],
    options=[
      @argparse.OptionArg("apple-lproj", long="apple-lproj"),
      @argparse.OptionArg("xcstrings", long="xcstrings"),
      @argparse.OptionArg("swift", long="swift"),
      @argparse.OptionArg("android-res", long="android-res"),
      @argparse.OptionArg("kotlin", long="kotlin"),
      @argparse.OptionArg("kotlin-package", long="kotlin-package"),
      @argparse.OptionArg("android-package", long="android-package"),
      @argparse.OptionArg("mbt", long="mbt"),
      @argparse.OptionArg("ts", long="ts"),
    ],
    positionals=[@argparse.PositionArg("strings")],
    about="Audit localization completeness and emit Apple .lproj/xcstrings/Swift, Android strings.xml/Kotlin, MoonBit, and TypeScript i18n bindings",
    arg_required_else_help=true,
  )
  let dev_cmd = @argparse.Command(
    "dev",
    flags=[
      @argparse.FlagArg(
        "open",
        long="open",
        about="Open the preview URL in the default browser once ready",
      ),
    ],
    options=[
      @argparse.OptionArg("project", long="project"),
      @argparse.OptionArg("source", long="source"),
      @argparse.OptionArg("dengui-dir", long="dengui-dir"),
      @argparse.OptionArg(
        "port",
        long="port",
        about="Port to listen on (default 4173, 0 for ephemeral)",
      ),
      @argparse.OptionArg(
        "host",
        long="host",
        about="Host interface to bind (default 127.0.0.1)",
      ),
    ],
    about="Run an incremental Web preview server with live reload and error overlay",
  )
  let root_cmd = @argparse.Command(
    "dengui",
    subcommands=[
      codegen_cmd, tokens_cmd, i18n_cmd, build_cmd, dev_cmd, inspect_cmd, link_cmd,
      drive_cmd, new_cmd, smoke_cmd, capture_cmd, verify_cmd,
    ],
    about="Build, inspect and drive cross-platform MoonBit applications",
    subcommand_required=true,
  )
  let matches = root_cmd.parse()
  match matches.subcommand {
    Some(("codegen", sub)) => run_codegen(sub)
    Some(("tokens", sub)) => run_tokens(sub)
    Some(("i18n", sub)) => run_i18n(sub)
    Some(("build", sub)) => run_build(sub)
    Some(("dev", sub)) => run_dev(sub)
    Some(("inspect", sub)) => run_inspect(sub)
    Some(("capture", sub)) => run_capture(sub)
    Some(("verify", sub)) => run_verify(sub)
    Some(("link", sub)) => run_link(sub)
    Some(("drive", sub)) => run_drive(sub)
    Some(("new", sub)) => run_new(sub)
    Some(("smoke", sub)) => run_smoke(sub)
    _ => fail("unknown subcommand")
  }
}
