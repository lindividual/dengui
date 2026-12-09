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
async fn write_output(path : String, content : String) -> Unit {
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
    write_output(swift_out, @codegen.emit_swift(schema))
  }
  if ts_out != "" {
    write_output(ts_out, @codegen.emit_ts(schema))
  }
  if mbt_out != "" {
    write_output(mbt_out, @codegen.emit_moonbit(schema))
  }
  if kt_out != "" {
    write_output(kt_out, @codegen.emit_kotlin(schema))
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
    "android" => {
      let args : Array[String] = if entry != "" {
        ["--entry", entry]
      } else {
        []
      }
      run_script(root, "hosts/android/build.sh", args)
    }
    "ios" => run_script(root, "hosts/ios/build-sim.sh", [])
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

  let app_pkg = "import {\n  \"dengui/bridge\",\n  \"dengui/\{dir}\",\n}\n\npkgtype(kind: \"foreign_library\")\n\noptions(\n  link: { \"js\": { \"format\": \"esm\" } },\n)\n"
  @fs.write_text(dir + "/app/moon.pkg", app_pkg)

  let entry_mbt = "///|\nlet initialized : Ref[Bool] = { val: false }\n\n///|\nfn ensure_init() -> Unit {\n  if !initialized.val {\n    initialized.val = true\n    @\{snake}.register()\n  }\n}\n\n///|\n#export_name(\"deng_setup\")\npub fn deng_setup() -> Unit { ensure_init() }\n\n///|\n#export_name(\"deng_snapshot\")\npub fn deng_snapshot() -> String { ensure_init(); @bridge.snapshot() }\n\n///|\n#export_name(\"deng_dispatch\")\npub fn deng_dispatch(event_json : String) -> String { ensure_init(); @bridge.dispatch(event_json) }\n\n///|\n#export_name(\"deng_resolve\")\npub fn deng_resolve(effect_id : Int32, result_json : String) -> String { ensure_init(); @bridge.resolve(effect_id, result_json) }\n\n///|\n#export_name(\"deng_set_env\")\npub fn deng_set_env(env_json : String) -> String { ensure_init(); @bridge.set_env(env_json) }\n\n///|\n#export_name(\"deng_debug\")\npub fn deng_debug(command_json : String) -> String { ensure_init(); @bridge.debug(command_json) }\n"
  @fs.write_text(dir + "/app/entry.mbt", entry_mbt)
  println("scaffolded app in \{dir}/")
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
    options=[
      @argparse.OptionArg("swift", long="swift"),
      @argparse.OptionArg("ts", long="ts"),
      @argparse.OptionArg("mbt", long="mbt"),
      @argparse.OptionArg("kotlin", long="kotlin"),
    ],
    positionals=[@argparse.PositionArg("schema")],
    about="Generate typed MoonBit, Swift, TypeScript, and Kotlin bindings from schema.json",
    arg_required_else_help=true,
  )
  let build_cmd = @argparse.Command(
    "build",
    flags=[@argparse.FlagArg("device", long="device")],
    options=[@argparse.OptionArg("entry", long="entry")],
    positionals=[@argparse.PositionArg("target")],
    about="Build macos, ios, xcframework, web, or android shell",
    arg_required_else_help=true,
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
  let root_cmd = @argparse.Command(
    "dengui",
    subcommands=[codegen_cmd, build_cmd, new_cmd, smoke_cmd],
    about="Unified CLI for dengui v2 (codegen, build, new, smoke)",
    subcommand_required=true,
  )
  let matches = root_cmd.parse()
  match matches.subcommand {
    Some(("codegen", sub)) => run_codegen(sub)
    Some(("build", sub)) => run_build(sub)
    Some(("new", sub)) => run_new(sub)
    Some(("smoke", sub)) => run_smoke(sub)
    _ => fail("unknown subcommand")
  }
}
