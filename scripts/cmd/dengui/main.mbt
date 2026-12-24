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
async fn format_mbt_with_moon_fmt(root : String, content : String) -> String {
  let dir = @fs.tmpdir(prefix="dengui-codegen")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let tmp_path = dir + "/format.mbtx"
  @fs.write_text(tmp_path, content)
  let res = @process.run("moon", ["fmt", "-q", tmp_path], cwd=root, accepted_exit_code=fn(
    _,
  ) {
    true
  })
  let formatted = if res.exit_code == 0 && @fs.exists(tmp_path) {
    @fs.read_text(tmp_path)
  } else {
    content
  }
  formatted
}

///|
async fn run_codegen(matches : @argparse.Matches) -> Unit {
  let root = @env.current_dir().unwrap_or(".")
  let schema_path = opt_value(matches, "schema")
  require(schema_path != "", "missing schema path")
  let check_only = flag_set(matches, "check")
  let protocol_mode = flag_set(matches, "protocol")
  let capabilities_mode = flag_set(matches, "capabilities")
  let slots_mode = flag_set(matches, "slots")
  let raw = @fs.read_text(schema_path)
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
      mbt_out != "" || swift_out != "" || kt_out != "" || js_out != "" || dts_out != "",
      "specify at least one of --mbt, --swift, --kotlin, --js, or --dts with --slots",
    )
    if mbt_out != "" {
      write_or_check_output(mbt_out, @codegen.emit_slots_moonbit(schema), check_only)
    }
    if swift_out != "" {
      write_or_check_output(swift_out, @codegen.emit_slots_swift(schema), check_only)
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
      write_or_check_output(dts_out, @codegen.emit_slots_dts(schema), check_only)
    }
    return
  }
  if capabilities_mode {
    let schema = match @codegen.parse_capability_schema(raw) {
      Ok(s) => s
      Err(e) => fail("capability schema error in \{schema_path}: \{e}")
    }
    let swift_out = opt_value(matches, "swift")
    let kt_out = opt_value(matches, "kotlin")
    let ts_out = opt_value(matches, "ts")
    require(
      swift_out != "" || kt_out != "" || ts_out != "",
      "specify at least one of --swift, --kotlin, or --ts with --capabilities",
    )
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
  let schema = match @codegen.parse_schema(raw) {
    Ok(s) => s
    Err(e) => fail("schema error in \{schema_path}: \{e}")
  }
  let swift_out = opt_value(matches, "swift")
  let swift_store_out = opt_value(matches, "swift-store")
  let ts_out = opt_value(matches, "ts")
  let mbt_out = opt_value(matches, "mbt")
  let kt_out = opt_value(matches, "kotlin")
  let kt_compose_out = opt_value(matches, "kotlin-compose")
  require(
    swift_out != "" ||
    swift_store_out != "" ||
    ts_out != "" ||
    mbt_out != "" ||
    kt_out != "" ||
    kt_compose_out != "",
    "specify at least one of --swift, --swift-store, --ts, --mbt, --kotlin, or --kotlin-compose",
  )
  if swift_out != "" {
    write_or_check_output(swift_out, @codegen.emit_swift(schema), check_only)
  }
  if swift_store_out != "" {
    write_or_check_output(
      swift_store_out,
      @codegen.emit_swift_store(schema),
      check_only,
    )
  }
  if ts_out != "" {
    write_or_check_output(ts_out, @codegen.emit_ts(schema), check_only)
  }
  if mbt_out != "" {
    let mbt_content = format_mbt_with_moon_fmt(
      root,
      @codegen.emit_moonbit(schema),
    )
    write_or_check_output(mbt_out, mbt_content, check_only)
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
  if kt_compose_out != "" {
    let kt_pkg = opt_value(matches, "kotlin-package")
    let content = if kt_pkg != "" {
      @codegen.emit_kotlin_compose(schema, package_name=kt_pkg)
    } else {
      @codegen.emit_kotlin_compose(schema)
    }
    write_or_check_output(kt_compose_out, content, check_only)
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
  if xcstrings_out != "" {
    write_or_check_output(
      xcstrings_out,
      @i18n.emit_xcstrings(spec),
      check_only,
      tool_label="i18n",
    )
  }
  if swift_out != "" {
    write_or_check_output(
      swift_out,
      @i18n.emit_swift(spec),
      check_only,
      tool_label="i18n",
    )
  }
  if android_res_out != "" {
    for pair in @i18n.emit_android_res(spec) {
      let path = @lib.join_path(android_res_out, "\{pair.0}/strings.xml")
      write_or_check_output(path, pair.1, check_only, tool_label="i18n")
    }
  }
  if kt_out != "" {
    let kt_pkg = opt_value(matches, "kotlin-package")
    let android_pkg = opt_value(matches, "android-package")
    let content = match (kt_pkg, android_pkg) {
      ("", "") => @i18n.emit_kotlin(spec)
      ("", ap) => @i18n.emit_kotlin(spec, android_package=ap)
      (kp, "") => @i18n.emit_kotlin(spec, package_name=kp)
      (kp, ap) => @i18n.emit_kotlin(spec, package_name=kp, android_package=ap)
    }
    write_or_check_output(kt_out, content, check_only, tool_label="i18n")
  }
  if mbt_out != "" {
    write_or_check_output(
      mbt_out,
      @i18n.emit_moonbit(spec),
      check_only,
      tool_label="i18n",
    )
  }
  if ts_out != "" {
    write_or_check_output(
      ts_out,
      @i18n.emit_ts(spec),
      check_only,
      tool_label="i18n",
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
    "android-ndk" => run_build_android_ndk(root, matches)
    "ios" =>
      match app {
        "madolumo_register" =>
          run_script(root, "hosts/ios/build-madolumo-register-sim.sh", [])
        "chat" => run_script(root, "hosts/ios/build-chat-sim.sh", [])
        _ => run_script(root, "hosts/ios/build-sim.sh", [])
      }
    "ios-sim" =>
      if !has_external_flags && entry == "" && is_dengui_root(root) {
        match app {
          "madolumo_register" =>
            run_script(root, "hosts/ios/build-madolumo-register-sim.sh", [])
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
  if flag_set(matches, "ui") || opt_value(matches, "source") != "" {
    new_project(matches)
    return
  }
  require(opt_value(matches, "id") == "", "--id requires --ui")
  let dir = opt_value(matches, "dir")
  let name_raw = opt_value(matches, "name")
  require(dir != "" && name_raw != "", "dir and --name are required")
  check_empty_project(dir)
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

  let entry_mbt = "///|\nlet initialized : Ref[Bool] = { val: false }\n\n///|\nfn ensure_init() -> Unit {\n  if !initialized.val {\n    initialized.val = true\n    @\{snake}.register()\n  }\n}\n\n///|\n#export_name(\"deng_setup\")\npub fn deng_setup() -> Unit { ensure_init() }\n\n///|\n#export_name(\"deng_snapshot\")\npub fn deng_snapshot() -> String { ensure_init(); @bridge.snapshot() }\n\n///|\n#export_name(\"deng_dispatch\")\npub fn deng_dispatch(event_json : String) -> String { ensure_init(); @bridge.dispatch(event_json) }\n\n///|\n#export_name(\"deng_resolve\")\npub fn deng_resolve(effect_id : Int32, result_json : String) -> String { ensure_init(); @bridge.resolve(effect_id, result_json) }\n\n///|\n#export_name(\"deng_set_env\")\npub fn deng_set_env(env_json : String) -> String { ensure_init(); @bridge.set_env(env_json) }\n\n///|\n#export_name(\"deng_debug\")\npub fn deng_debug(command_json : String) -> String { ensure_init(); @bridge.debug(command_json) }\n\n///|\n#export_name(\"deng_snapshot_bin\")\npub fn deng_snapshot_bin() -> Bytes { ensure_init(); @bridge.snapshot_bin() }\n\n///|\n#export_name(\"deng_dispatch_bin\")\npub fn deng_dispatch_bin(event_utf8 : Bytes) -> Bytes { ensure_init(); @bridge.dispatch_bin(event_utf8) }\n\n///|\n#export_name(\"deng_resolve_bin\")\npub fn deng_resolve_bin(effect_id : Int32, result_utf8 : Bytes) -> Bytes { ensure_init(); @bridge.resolve_bin(effect_id, result_utf8) }\n\n///|\n#export_name(\"deng_set_env_bin\")\npub fn deng_set_env_bin(env_utf8 : Bytes) -> Bytes { ensure_init(); @bridge.set_env_bin(env_utf8) }\n"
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
    flags=[
      @argparse.FlagArg("check", long="check"),
      @argparse.FlagArg("protocol", long="protocol"),
      @argparse.FlagArg("capabilities", long="capabilities"),
      @argparse.FlagArg("slots", long="slots"),
    ],
    options=[
      @argparse.OptionArg("swift", long="swift"),
      @argparse.OptionArg("swift-store", long="swift-store"),
      @argparse.OptionArg("ts", long="ts"),
      @argparse.OptionArg("js", long="js"),
      @argparse.OptionArg("dts", long="dts"),
      @argparse.OptionArg("mbt", long="mbt"),
      @argparse.OptionArg("kotlin", long="kotlin"),
      @argparse.OptionArg("kotlin-compose", long="kotlin-compose"),
      @argparse.OptionArg("kotlin-package", long="kotlin-package"),
    ],
    positionals=[@argparse.PositionArg("schema")],
    about="Generate typed MoonBit, Swift, TypeScript, and Kotlin bindings (or cross-host protocol layer with --protocol) from schema.json",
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
