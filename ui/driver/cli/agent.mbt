///|
// Read bytes up to each newline so that an invalid UTF-8 sequence only
// rejects its own command. Malformed input must never echo field data.
fn[Model, Event] reply(
  driver : @driver.Driver[Model, Event],
  line : Bytes,
) -> Json {
  let input = @json.parse(@utf8.decode(line)) catch { _ => Json::null() }
  guard input is Object(_) else {
    guard driver.command({ "cmd": "state" }) is Object(fields) else {
      return { "ok": false, "error": "expected one JSON command object" }
    }
    fields["ok"] = false
    fields["error"] = "expected one JSON command object"
    return Json::object(fields)
  }
  driver.command(input)
}

///|
/// Serve a single native headless session over standard input and output.
/// One UTF-8 JSON command produces one JSON line. Read `state` or `inspect`
/// to obtain the first revision. A rejected command does not end the
/// session. EOF releases it. No host effects or network listeners are run.
pub async fn[Model, Event] serve(
  core : @core.Core[Model, Event],
  key~ : String = "main",
  viewport? : Json,
  restart? : () -> @core.Core[Model, Event],
  strings? : @i18n.StringSpec,
) -> Unit {
  let driver = match @driver.Driver::new(core, key~, restart?, strings?) {
    Ok(value) => value
    Err(message) => fail(message)
  }
  if viewport is Some(start) {
    guard start is { "cmd": "viewport", .. } &&
      driver.command(start) is { "ok": true, .. } else {
      fail("invalid initial viewport")
    }
  }
  while @stdio.stdin.read_until(b"\n") is Some(line) {
    let response = reply(driver, line)
    @stdio.stdout.write(@utf8.encode(response.stringify() + "\n"))
  }
}

///|
async fn load_strings_file(path : String) -> @i18n.StringSpec {
  let raw = @fs.read_text(path)
  match @i18n.parse_strings(raw) {
    Ok(spec) => spec
    Err(err) => fail("invalid strings catalog '" + path + "': " + err)
  }
}

///|
/// Native agent entry point shared by generated apps and single-file
/// previews. The CLI passes a slice key and a script path or `--stdio`.
///
/// Supply a fresh core factory to enable cold restart in the same session.
/// `async fn main { @cli.run(@client.runtime(), restart=@client.runtime) }`
pub async fn[Model, Event] run(
  core : @core.Core[Model, Event],
  restart? : () -> @core.Core[Model, Event],
  strings? : @i18n.StringSpec,
) -> Unit {
  let raw_args = @env.args()
  guard raw_args.length() >= 3 else {
    fail("expected a slice and command file or --stdio from dengui inspect")
  }
  let key = raw_args[1]
  let positional : Array[String] = []
  let mut strings_path : String? = None
  let mut i = 2
  while i < raw_args.length() {
    let arg = raw_args[i]
    if arg == "--strings" {
      guard i + 1 < raw_args.length() else {
        fail("expected file path after --strings")
      }
      strings_path = Some(raw_args[i + 1])
      i += 2
    } else {
      positional.push(arg)
      i += 1
    }
  }
  let resolved_strings = match strings_path {
    Some(path) => Some(load_strings_file(path))
    None => strings
  }
  match positional {
    ["--stdio"] => serve(core, key~, restart?, strings?=resolved_strings)
    ["--stdio", options] =>
      serve(
        core,
        key~,
        viewport=@json.parse(options),
        restart?,
        strings?=resolved_strings,
      )
    [script] => {
      guard @json.parse(@fs.read_text(script)) is Array(steps) else {
        fail("expected a JSON command array from dengui inspect")
      }
      println(
        @driver.run(core, steps, key~, restart?, strings?=resolved_strings).stringify(),
      )
    }
    _ =>
      fail("expected a slice and command file or --stdio from dengui inspect")
  }
}
