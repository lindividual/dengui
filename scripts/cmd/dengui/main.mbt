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
  let raw = @fs.read_text(schema_path)
  let schema = match @codegen.parse_schema(raw) {
    Ok(s) => s
    Err(e) => fail("schema error in \{schema_path}: \{e}")
  }
  let swift_out = opt_value(matches, "swift")
  let ts_out = opt_value(matches, "ts")
  let mbt_out = opt_value(matches, "mbt")
  let kt_out = opt_value(matches, "kotlin")
  require(
    swift_out != "" || ts_out != "" || mbt_out != "" || kt_out != "",
    "specify at least one of --swift, --ts, --mbt, or --kotlin",
  )
  if swift_out != "" {
    write_or_check_output(swift_out, @codegen.emit_swift(schema), check_only)
  }
  if ts_out != "" {
    write_or_check_output(ts_out, @codegen.emit_ts(schema), check_only)
  }
  if mbt_out != "" {
    write_or_check_output(mbt_out, @codegen.emit_moonbit(schema), check_only)
  }
  if kt_out != "" {
    let kt_pkg = opt_value(matches, "kotlin-package")
    let content = if kt_pkg != "" {
      @codegen.emit_kotlin(schema, package_name=kt_pkg)
    } else {
      @codegen.emit_kotlin(schema)
    }
    write_or_check_output(kt_out, content, check_only)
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
  match @tokens.audit_tokens(spec) {
    Ok(results) =>
      if results.length() > 0 {
        println("audit ok: \{results.length()} contrast checks passed")
      }
    Err(errs) => {
      for err in errs {
        println("contrast error: \{err}")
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
  if css_out != "" {
    write_or_check_output(
      css_out,
      @tokens.emit_css(spec),
      check_only,
      tool_label="tokens",
    )
  }
  if swift_out != "" {
    write_or_check_output(
      swift_out,
      @tokens.emit_swift(spec),
      check_only,
      tool_label="tokens",
    )
  }
  if kt_out != "" {
    let kt_pkg = opt_value(matches, "kotlin-package")
    let content = if kt_pkg != "" {
      @tokens.emit_kotlin(spec, package_name=kt_pkg)
    } else {
      @tokens.emit_kotlin(spec)
    }
    write_or_check_output(kt_out, content, check_only, tool_label="tokens")
  }
  if ts_out != "" {
    write_or_check_output(
      ts_out,
      @tokens.emit_ts(spec),
      check_only,
      tool_label="tokens",
    )
  }
  if mbt_out != "" {
    write_or_check_output(
      mbt_out,
      @tokens.emit_moonbit(spec),
      check_only,
      tool_label="tokens",
    )
  }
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
  let entry = opt_value(matches, "entry")
  let app = opt_value(matches, "app")
  let device = flag_set(matches, "device")
  match target {
    "macos" => {
      let args : Array[String] = if entry != "" { [entry] } else { [] }
      run_script(root, "hosts/macos/build.sh", args)
    }
    "web" => {
      let args : Array[String] = if entry != "" { [entry] } else { [] }
      run_script(root, "hosts/web/build.sh", args)
    }
    "android" =>
      match app {
        "madolumo_register" =>
          run_script(root, "hosts/android/build-madolumo-register.sh", [])
        _ => {
          let args : Array[String] = if entry != "" {
            ["--entry", entry]
          } else {
            []
          }
          run_script(root, "hosts/android/build.sh", args)
        }
      }
    "ios" =>
      match app {
        "madolumo_register" =>
          run_script(root, "hosts/ios/build-madolumo-register-sim.sh", [])
        "chat" => run_script(root, "hosts/ios/build-chat-sim.sh", [])
        _ => run_script(root, "hosts/ios/build-sim.sh", [])
      }
    "xcframework" => {
      let args : Array[String] = []
      if entry != "" {
        args.push("--entry")
        args.push(entry)
      }
      if device {
        args.push("--device")
      }
      run_script(root, "hosts/ios/build-xcframework.sh", args)
    }
    other =>
      fail(
        "unsupported build target '\{other}' (use macos|ios|xcframework|web|android)",
      )
  }
}

///|
async fn run_new(matches : @argparse.Matches) -> Unit {
  let dir = opt_value(matches, "dir")
  let name_raw = opt_value(matches, "name")
  require(dir != "" && name_raw != "", "dir and --name are required")
  let snake = @codegen.to_snake_case(name_raw)
  let pascal = @codegen.to_pascal_case(name_raw)
  @fs.mkdir(dir + "/app", recursive=true, allow_existing=true)

  let pkg_pkg =
    #|import {
    #|  "dengui/core",
    #|  "dengui/bridge",
    #|  "moonbitlang/core/json",
    #|}
    #|
    #|import {
    #|  "dengui/testing",
    #|} for "test"
    #|
  @fs.write_text(dir + "/moon.pkg", pkg_pkg)

  let model_code = "///|\npub(all) struct \{pascal}Model {\n  count : Int32\n}\n\n" +
    "///|\npub(all) enum \{pascal}Event {\n  Increment\n}\n\n" +
    "///|\npub fn \{snake}_init() -> @core.UpdateResult[\{pascal}Model, \{pascal}Event] {\n  @core.pure({ count: 0 })\n}\n\n" +
    "///|\npub fn \{snake}_update(ev : \{pascal}Event, model : \{pascal}Model) -> @core.UpdateResult[\{pascal}Model, \{pascal}Event] {\n" +
    "  match ev {\n    Increment => @core.pure({ count: model.count + 1 })\n  }\n}\n\n" +
    "///|\npub fn \{snake}_view_model(model : \{pascal}Model, env : @core.Environment) -> Json {\n" +
    "  Json::object({ \"count\": Json::number(model.count.to_double()), \"compact\": Json::boolean(env.is_compact()) })\n}\n\n" +
    "///|\npub fn \{snake}_decode_event(json : Json) -> Result[\{pascal}Event, String] {\n" +
    "  guard json is Object(obj) else { return Err(\"expected object\") }\n" +
    "  match obj.get(\"type\") {\n    Some(String(\"increment\")) => Ok(Increment)\n    _ => Err(\"unknown event\")\n  }\n}\n\n" +
    "///|\npub fn spec() -> @core.AppSpec[\{pascal}Model, \{pascal}Event] {\n" +
    "  @core.AppSpec::new(init=\{snake}_init, update=\{snake}_update, view_model=\{snake}_view_model, decode_event=\{snake}_decode_event)\n}\n\n" +
    "///|\npub fn register() -> Unit {\n  ignore(@bridge.register(spec()))\n}\n"
  @fs.write_text(dir + "/" + snake + ".mbt", model_code)

  let test_code = "///|\ntest \"\{snake} increments cleanly\" {\n" +
    "  let app = @testing.TestApp::start(@\{snake}.spec())\n" +
    "  app.assert_vm_eq(\"count\", Json::number(0.0))\n" +
    "  app.dispatch(@\{snake}.\{pascal}Event::Increment)\n" +
    "  app.assert_vm_eq(\"count\", Json::number(1.0))\n" +
    "  app.assert_settled()\n}\n"
  @fs.write_text(dir + "/" + snake + "_test.mbt", test_code)

  let schema_json = "{\n  \"name\": \"\{pascal}\",\n  \"view_model\": [\n    { \"name\": \"count\", \"type\": \"int\" },\n    { \"name\": \"compact\", \"type\": \"bool\" }\n  ],\n  \"events\": [\n    { \"name\": \"increment\", \"fields\": [] }\n  ]\n}\n"
  @fs.write_text(dir + "/schema.json", schema_json)

  let tokens_json =
    #|{
    #|  "name": "
  let tokens_json = tokens_json +
    pascal +
    (
      #|App",
      #|  "colors": [
      #|    {
      #|      "group": "accent",
      #|      "tokens": [
      #|        { "name": "primary", "light": "#30714A", "dark": "#78E5A4" },
      #|        { "name": "on_primary", "light": "#FFFFFF", "dark": "#17171A" }
      #|      ]
      #|    },
      #|    {
      #|      "group": "ink",
      #|      "tokens": [
      #|        { "name": "primary", "light": "#000000", "dark": "#FFFFFF", "ios": "system:label", "android": "m3:onSurface" }
      #|      ]
      #|    },
      #|    {
      #|      "group": "surface",
      #|      "tokens": [
      #|        { "name": "page", "light": "#F2F2F7", "dark": "#000000", "ios": "system:systemGroupedBackground", "android": "m3:background" }
      #|      ]
      #|    }
      #|  ],
      #|  "dimensions": [
      #|    {
      #|      "group": "space",
      #|      "unit": "pt",
      #|      "tokens": [
      #|        { "name": "tight", "value": 8 },
      #|        { "name": "block", "value": 16 },
      #|        { "name": "section", "value": 24 }
      #|      ]
      #|    }
      #|  ],
      #|  "contrast_checks": [
      #|    { "fg": "accent.on_primary", "bg": "accent.primary", "mode": "both", "min_ratio": 4.5 }
      #|  ]
      #|}
      #|
    )
  @fs.write_text(dir + "/tokens.json", tokens_json)

  let app_pkg = "import {\n  \"dengui/bridge\",\n  \"dengui/\{dir}\",\n}\n\npkgtype(kind: \"foreign_library\")\n\noptions(\n  link: { \"js\": { \"format\": \"esm\" } },\n)\n"
  @fs.write_text(dir + "/app/moon.pkg", app_pkg)

  let entry_mbt = "///|\nlet initialized : Ref[Bool] = { val: false }\n\n///|\nfn ensure_init() -> Unit {\n  if !initialized.val {\n    initialized.val = true\n    @\{snake}.register()\n  }\n}\n\n///|\n#export_name(\"deng_setup\")\npub fn deng_setup() -> Unit { ensure_init() }\n\n///|\n#export_name(\"deng_snapshot\")\npub fn deng_snapshot() -> String { ensure_init(); @bridge.snapshot() }\n\n///|\n#export_name(\"deng_dispatch\")\npub fn deng_dispatch(event_json : String) -> String { ensure_init(); @bridge.dispatch(event_json) }\n\n///|\n#export_name(\"deng_resolve\")\npub fn deng_resolve(effect_id : Int32, result_json : String) -> String { ensure_init(); @bridge.resolve(effect_id, result_json) }\n\n///|\n#export_name(\"deng_set_env\")\npub fn deng_set_env(env_json : String) -> String { ensure_init(); @bridge.set_env(env_json) }\n\n///|\n#export_name(\"deng_debug\")\npub fn deng_debug(command_json : String) -> String { ensure_init(); @bridge.debug(command_json) }\n"
  @fs.write_text(dir + "/app/entry.mbt", entry_mbt)
  println("scaffolded app in \{dir}/")
  println(
    "next: dengui codegen \{dir}/schema.json --swift ... --kotlin ... --ts ...",
  )
  println(
    "next: dengui tokens \{dir}/tokens.json --css ... --swift ... --kotlin ... --ts ...",
  )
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
    flags=[@argparse.FlagArg("check", long="check")],
    options=[
      @argparse.OptionArg("swift", long="swift"),
      @argparse.OptionArg("ts", long="ts"),
      @argparse.OptionArg("mbt", long="mbt"),
      @argparse.OptionArg("kotlin", long="kotlin"),
      @argparse.OptionArg("kotlin-package", long="kotlin-package"),
    ],
    positionals=[@argparse.PositionArg("schema")],
    about="Generate typed MoonBit, Swift, TypeScript, and Kotlin bindings from schema.json",
    arg_required_else_help=true,
  )
  let build_cmd = @argparse.Command(
    "build",
    flags=[@argparse.FlagArg("device", long="device")],
    options=[
      @argparse.OptionArg("entry", long="entry"),
      @argparse.OptionArg("app", long="app"),
    ],
    positionals=[@argparse.PositionArg("target")],
    about="Build macos, ios, xcframework, web, or android shell",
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
    options=[@argparse.OptionArg("name", long="name")],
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
  let root_cmd = @argparse.Command(
    "dengui",
    subcommands=[
      codegen_cmd, tokens_cmd, build_cmd, drive_cmd, new_cmd, smoke_cmd,
    ],
    about="Unified CLI for dengui v2 (codegen, tokens, build, drive, new, smoke)",
    subcommand_required=true,
  )
  let matches = root_cmd.parse()
  match matches.subcommand {
    Some(("codegen", sub)) => run_codegen(sub)
    Some(("tokens", sub)) => run_tokens(sub)
    Some(("build", sub)) => run_build(sub)
    Some(("drive", sub)) => run_drive(sub)
    Some(("new", sub)) => run_new(sub)
    Some(("smoke", sub)) => run_smoke(sub)
    _ => fail("unknown subcommand")
  }
}
