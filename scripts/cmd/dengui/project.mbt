///|
#derive(FromJson, ToJson)
priv struct Project {
  name : String
  id : String
  entry : String
  slice : String
  arch : String?
  linked_web : Bool?
  web_slots : String?
}

///|
fn Project::is_v3(self : Project) -> Bool {
  self.arch == Some("v3")
}

///|
fn is_v3_source(src : String) -> Bool {
  src.contains("@v3.") || src.contains("@wire_v3.")
}

///|
fn Project::validate(self : Project) -> Unit raise {
  require(
    self.name.trim() != "" && self.name.iter().all(c => !c.is_ascii_control()),
    "expected a nonempty, single-line app name",
  )
  let parts = self.id.split(".").map(s => s.to_owned()).to_array()
  require(
    parts.length() >= 2 &&
    parts.all(part => {
      part.iter().next() is Some(c) &&
      c.is_ascii_alphabetic() &&
      part.iter().all(c => c.is_ascii_alphabetic() || c.is_ascii_digit())
    }),
    "expected a dotted app ID such as org.example.counter (letters and digits, each part starts with a letter)",
  )
  require(
    self.entry
    .split("/")
    .all(part => {
      part != "" &&
      part != "." &&
      part != ".." &&
      part
      .iter()
      .all(c => {
        c.is_ascii_alphabetic() || c.is_ascii_digit() || c == '_' || c == '-'
      })
    }) &&
    !self.entry.has_prefix("-"),
    "expected a relative MoonBit entry package inside the project",
  )
  require(
    self.slice != "" &&
    self.slice
    .iter()
    .all(c => {
      c.is_ascii_alphabetic() ||
      c.is_ascii_digit() ||
      c == '_' ||
      c == '-' ||
      c == '.'
    }) &&
    self.slice != "__proto__",
    "expected a slice name using letters, digits, dots, underscores or hyphens",
  )
  require(
    self.arch is None || self.arch == Some("v2") || self.arch == Some("v3"),
    "expected arch to be 'v2' or 'v3'",
  )
  if self.web_slots is Some(rel) {
    require(
      (rel.has_suffix(".js") || rel.has_suffix(".mjs")) &&
      !rel.has_prefix("-") &&
      rel
      .split("/")
      .all(part => {
        part != "" &&
        part != "." &&
        part != ".." &&
        part
        .iter()
        .all(c => {
          c.is_ascii_alphabetic() ||
          c.is_ascii_digit() ||
          c == '_' ||
          c == '-' ||
          c == '.'
        })
      }),
      "expected a relative .js or .mjs path inside the project for web_slots",
    )
  }
}

///|
fn project_id(dir : String, explicit : String) -> String raise {
  if explicit != "" {
    return explicit
  }
  let mut slug = ""
  for c in @lib.base_name(dir).to_lower() {
    if c.is_ascii_lowercase() || c.is_ascii_digit() {
      slug += c.to_string()
    }
  }
  require(slug != "", "pass --id org.example.myapp for a non-ASCII folder name")
  "org.example." +
  (if slug.iter().next() is Some(c) && c.is_ascii_digit() { "app" } else { "" }) +
  slug
}

///|
fn sdk_relative_to(project : String, sdk : String) -> String {
  let a = project.split("/").to_array()
  let b = sdk.split("/").to_array()
  let mut n = 0
  while n < a.length() && n < b.length() && a[n] == b[n] {
    n += 1
  }
  let path = Array::make(a.length() - n, "..")
  for i in n..<b.length() {
    path.push(b[i].to_owned())
  }
  path.join("/")
}

///|
async fn new_project(matches : @argparse.Matches) -> Unit {
  let cwd = @env.current_dir().unwrap_or(".")
  let sdk = resolve_dengui_dir(cwd, opt_value(matches, "dengui-dir"))
  let raw = opt_value(matches, "dir")
  require(raw != "", "expected a project directory")
  let dir = @lib.resolve_path(cwd, raw)
  let id = project_id(dir, opt_value(matches, "id"))
  let name = opt_value(matches, "name")
  let source = opt_value(matches, "source")
  let client = if source != "" { Some(read_client(cwd, source)) } else { None }
  let use_v3 = flag_set(matches, "v3") ||
    (match client {
      Some(text) => is_v3_source(text)
      None => false
    })
  let project : Project = {
    id,
    name: if name == "" {
      @lib.base_name(dir)
    } else {
      name
    },
    entry: "app",
    slice: "main",
    arch: if use_v3 { Some("v3") } else { None },
    linked_web: if use_v3 { None } else { Some(true) },
    web_slots: None,
  }
  project.validate()
  check_empty_project(dir)
  if use_v3 {
    write_v3_project(dir, sdk, project, client)
    ignore(run_cmd_checked("moon", ["fmt", "client", "app"], dir))
    println("Created V3 project at " + dir + "/client/client.mbt")
    println(
      "From the project directory, run moon test client or dengui dev --project .",
    )
  } else {
    write_project(dir, sdk, project, client)
    ignore(run_cmd_checked("moon", ["fmt", "client", "app", "agent"], dir))
    println("Created " + dir + "/client/client.mbt")
    println(
      "From the project directory, run moon test client, dengui inspect and dengui build web",
    )
  }
}

///|
async fn write_v3_project(
  dir : String,
  sdk : String,
  project : Project,
  custom : String?,
) -> Unit {
  let template = sdk + "/scripts/templates/v3/"
  let client = match custom {
    Some(text) => text
    None =>
      @fs.read_text(template + "client.mbt.in").replace(
        old="__TITLE__",
        new=Json(project.name).stringify(),
      )
  }
  let entry = @fs.read_text(template + "entry.mbt.in")
  let module_name = "local/" + project.id.replace_all(old=".", new="_").to_lower()
  let manifest =
    $|name = "\{module_name}"
    #|version = "0.1.0"
    #|preferred_target = "native"
    #|
    #|import {
    #|  "dengui@0.10.0-rc.1",
    #|}
    #|
  let mut client_pkg =
    #|import {
    #|  "moonbitlang/core/json",
    #|  "dengui/core",
    #|  "dengui/wire_v3",
    #|  "dengui/v3",
    #|}
    #|
  if custom is None {
    let test_pkg =
      #|
      #|import {
      #|  "dengui/v3",
      #|} for "test"
      #|
    client_pkg += test_pkg
  }
  let entry_pkg =
    #|import {
    #|  "moonbitlang/core/json",
    #|  "dengui/v3",
    $|  "\{module_name}/client",
    #|}
    #|
    #|supported_targets = "+all"
    #|pkgtype(kind: "foreign_library")
    #|
    #|options(
    #|  link: { "js": { "format": "esm" } },
    #|)
    #|
  @fs.mkdir(dir, recursive=true, allow_existing=true)
  @fs.mkdir(dir + "/client")
  @fs.mkdir(dir + "/app")
  let files : Map[String, String] = {
    "moon.mod": manifest,
    "dengui.json": Json(project).stringify(indent=2) + "\n",
    ".gitignore": "_build/\n.mooncakes/\ndist/\nmoon.work\n",
    "client/moon.pkg": client_pkg,
    "client/client.mbt": client,
    "app/moon.pkg": entry_pkg,
    "app/entry.mbt": entry,
  }
  if custom is None {
    files["client/client_test.mbt"] = @fs.read_text(
      template + "client_test.mbt.in",
    )
  }
  for path, contents in files {
    @fs.write_text(dir + "/" + path, contents, create_mode=CreateNew)
  }
  link_sdk(dir, sdk)
}

///|
async fn write_project(
  dir : String,
  sdk : String,
  project : Project,
  custom : String?,
) -> Unit {
  let template = sdk + "/scripts/templates/ui/"
  let client = match custom {
    Some(text) => text
    None =>
      @fs.read_text(template + "client.mbt.in").replace(
        old="__TITLE__",
        new=Json(project.name).stringify(),
      )
  }
  let id = project.id
  let entry = @fs.read_text(template + "entry.mbt.in")
  let module_name = "local/" + id.replace_all(old=".", new="_").to_lower()
  let manifest =
    $|name = "\{module_name}"
    #|version = "0.1.0"
    #|preferred_target = "native"
    #|
    #|import {
    #|  "dengui@0.8.0-rc.1",
    #|}
    #|
  let mut client_pkg = "import {\n  \"dengui/core\",\n  \"dengui/ui\",\n"
  if client.contains("@rows.") {
    client_pkg += "  \"dengui/ui/rows\",\n"
  }
  if client.contains("@navigation.") {
    client_pkg += "  \"dengui/navigation\",\n"
  }
  client_pkg += "}\n"
  if custom is None {
    client_pkg += "\nimport {\n  \"dengui/ui/driver\",\n} for \"test\"\n"
  }
  let agent_pkg =
    #|import {
    $|  "\{module_name}/client",
    #|  "dengui/ui/driver/cli" @cli,
    #|}
    #|
    #|supported_targets = "native"
    #|pkgtype(kind: "executable")
    #|
  let entry_pkg =
    #|import {
    #|  "dengui/bridge",
    $|  "\{module_name}/client",
    #|}
    #|
    #|#cfg(target="js")
    #|import { "dengui/hosts/web/runtime" @web }
    #|
    #|supported_targets = "+all"
    #|pkgtype(kind: "foreign_library")
    #|
    #|options(
    #|  link: { "js": { "format": "esm" } },
    #|)
    #|
  @fs.mkdir(dir, recursive=true, allow_existing=true)
  @fs.mkdir(dir + "/client")
  @fs.mkdir(dir + "/app")
  @fs.mkdir(dir + "/agent")
  let files : Map[String, String] = {
    "moon.mod": manifest,
    "dengui.json": Json(project).stringify(indent=2) + "\n",
    ".gitignore": "_build/\n.mooncakes/\ndist/\nmoon.work\n",
    "client/moon.pkg": client_pkg,
    "client/client.mbt": client,
    "app/moon.pkg": entry_pkg,
    "app/entry.mbt": entry,
    "agent/moon.pkg": agent_pkg,
    "agent/main.mbt": @fs.read_text(template + "agent.mbt.in"),
  }
  if custom is None {
    files["client/client_test.mbt"] = @fs.read_text(
      template + "client_test.mbt.in",
    )
  }
  for path, contents in files {
    @fs.write_text(dir + "/" + path, contents, create_mode=CreateNew)
  }
  link_sdk(dir, sdk)
}

///|
async fn read_client(cwd : String, source : String) -> String {
  let path = @lib.resolve_path(cwd, source)
  require(
    path.has_suffix(".mbt") &&
    !path.has_suffix("_test.mbt") &&
    !path.has_suffix("_wbtest.mbt"),
    "--source expects a .mbt client file",
  )
  let text = @fs.read_text(path)
  require(!text.trim().is_empty(), "empty MoonBit source: " + path)
  text
}

///|
priv struct ProjectInput {
  root : String
  project : Project
  output_root : String
  temporary : Bool
}

///|
async fn ProjectInput::close(self : ProjectInput) -> Unit {
  if self.temporary {
    @fs.remove(self.root, recursive=true, allow_missing=true)
  }
}

///|
fn preview_slug(name : String) -> String {
  let bytes = @utf8.encode(name)
  if bytes.length() <= 96 &&
    name.iter().all(c => c.is_ascii_lowercase() || c.is_ascii_digit()) {
    return "p" + name
  }
  if bytes.length() <= 64 {
    let text = StringBuilder()
    text.write_char('x')
    for b in bytes {
      if b < 16 {
        text.write_char('0')
      }
      text.write_string(b.to_int().to_string(radix=16))
    }
    return text.to_string()
  }
  let mut hash = 0xcbf29ce484222325UL
  for b in bytes {
    hash = (hash ^ b.to_int().to_uint64()) * 0x100000001b3UL
  }
  "h" + hash.to_string(radix=16)
}

///|
fn source_project(source : String) -> Project raise {
  let file = @lib.base_name(source)
  require(
    file.has_suffix(".mbt") && file.length() > 4,
    "expected a named .mbt source",
  )
  let name = file[:file.length() - 4].to_owned()
  let project : Project = {
    id: "org.dengui.preview." + preview_slug(name),
    name,
    entry: "app",
    slice: "main",
    arch: None,
    linked_web: Some(true),
    web_slots: None,
  }
  project.validate()
  project
}

///|
async fn project_input(
  cwd : String,
  matches : @argparse.Matches,
) -> ProjectInput {
  let dir = opt_value(matches, "project")
  let source = opt_value(matches, "source")
  if source == "" {
    let root = @fs.realpath(@lib.resolve_path(cwd, dir))
    return {
      root,
      project: read_project(root),
      output_root: root + "/dist",
      temporary: false,
    }
  }
  require(dir == "", "choose either --project or --source")
  let project = source_project(source)
  let sdk = resolve_dengui_dir(cwd, opt_value(matches, "dengui-dir"))
  let client = read_client(cwd, source)
  let use_v3 = is_v3_source(client)
  let project : Project = if use_v3 {
    { ..project, arch: Some("v3"), linked_web: None }
  } else {
    project
  }
  let root = @fs.realpath(@fs.tmpdir(prefix="dengui-source"))
  let result : ProjectInput = {
    root,
    project,
    output_root: cwd + "/dist/" + project.id,
    temporary: true,
  }
  errdefer @async.protect_from_cancel(() => result.close())
  if use_v3 {
    write_v3_project(root, sdk, project, Some(client))
  } else {
    write_project(root, sdk, project, Some(client))
  }
  result
}

///|
async fn link_sdk(dir : String, sdk : String) -> Unit {
  let local_sdk = sdk_relative_to(@fs.realpath(dir), sdk)
  let manifest = dir + "/moon.work"
  let workspace = "members = [\".\", " + Json(local_sdk).stringify() + "]\n"
  if @fs.exists(manifest) {
    require(
      @fs.read_text(manifest) == workspace,
      "existing moon.work differs. Add the SDK to the existing workspace manually",
    )
    return
  }
  @fs.write_text(manifest, workspace, create_mode=CreateNew)
}

///|
async fn run_link(matches : @argparse.Matches) -> Unit {
  let cwd = @env.current_dir().unwrap_or(".")
  let dir = @fs.realpath(@lib.resolve_path(cwd, opt_value(matches, "project")))
  let sdk = resolve_dengui_dir(cwd, opt_value(matches, "dengui-dir"))
  ignore(read_project(dir))
  link_sdk(dir, sdk)
  println(Json::object({ "project": Json(dir), "sdk": Json(sdk) }).stringify())
}

///|
async fn check_empty_project(dir : String) -> Unit {
  if @fs.exists(dir) {
    require(
      @fs.kind(dir, follow_symlink=false) == Directory &&
      @fs.readdir(dir).is_empty(),
      "refusing to overwrite an existing file, symlink or nonempty folder: " +
      dir,
    )
  }
}

///|
async fn in_moon_module(dir : String) -> Bool {
  let mut current = @fs.realpath(dir)
  while current != "" {
    if has_moon_mod(current) {
      return true
    }
    current = parent_dir(current)
  }
  false
}

///|
async fn read_project(dir : String) -> Project {
  let manifest = dir + "/dengui.json"
  require(@fs.exists(manifest), "no dengui.json in " + dir)
  let text = @fs.read_text(manifest)
  let project : Project = @json.from_json(@json.parse(text)) catch {
    err => fail("invalid " + manifest + ": \{err}")
  }
  project.validate()
  require(in_moon_module(dir), "no MoonBit module containing " + dir)
  let entry = dir + "/" + project.entry
  require(@fs.exists(entry + "/moon.pkg"), "missing " + entry + "/moon.pkg")
  require(
    @lib.relative_subpath(@fs.realpath(dir), @fs.realpath(entry)) is Some(_),
    "entry must be inside " + dir,
  )
  if project.web_slots is Some(rel) {
    let slots = dir + "/" + rel
    require(@fs.exists(slots), "missing web_slots file " + slots)
    require(
      @lib.relative_subpath(@fs.realpath(dir), @fs.realpath(slots)) is Some(_),
      "web_slots must be inside " + dir,
    )
  }
  project
}

///|
fn escape_markup(s : String) -> String {
  s
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
  .replace_all(old="\"", new="&quot;")
  .replace_all(old="'", new="&#39;")
}

///|
priv struct AppBuild {
  project : Project
  root : String
  sdk : String
  out : String
}

///|
async fn run_project_build(cwd : String, matches : @argparse.Matches) -> Unit {
  let target = opt_value(matches, "target")
  require(
    ["web", "macos", "ios", "android"].contains(target),
    "use web, macos, ios or android with a UI project",
  )
  for name in ["core", "entry", "app"] {
    require(
      opt_value(matches, name) == "",
      "configure the app in dengui.json instead of --" + name,
    )
  }
  require(
    target == "ios" || !flag_set(matches, "device"),
    "--device requires ios",
  )
  require(
    target == "android" || opt_value(matches, "abi") == "",
    "--abi requires android",
  )
  let minify = flag_set(matches, "minify")
  require(!minify || target == "web", "--minify requires web")
  let sdk = resolve_dengui_dir(cwd, opt_value(matches, "dengui-dir"))
  let input = project_input(cwd, matches)
  defer @async.protect_from_cancel(() => input.close())
  let root = input.root
  let project = input.project
  let dest = opt_value(matches, "out")
  let device = flag_set(matches, "device")
  let release = flag_set(matches, "release")
  let benchmark = flag_set(matches, "benchmark")
  require(
    !benchmark || (target == "android" && !release),
    "--benchmark requires android and cannot be combined with --release",
  )
  let variant = if device {
    "ios-device"
  } else if benchmark {
    "android-benchmark"
  } else if release && target == "android" {
    "android-release"
  } else {
    target
  }
  let out = if dest == "" {
    input.output_root + "/" + (if device { "ios-device" } else { target })
  } else {
    @lib.resolve_path(cwd, dest)
  }
  let abis = if target == "android" { android_abis(matches) } else { [] }
  let work = out + "/.dengui-staging"
  @fs.mkdir(out, recursive=true, allow_existing=true)
  require(
    @fs.kind(out, follow_symlink=false) == Directory,
    "use an output directory, not a symlink",
  )
  @fs.mkdir(work) catch {
    e =>
      fail(
        "cannot create " +
        work +
        " (check for another build or an interrupted build): \{e}",
      )
  }
  let build : AppBuild = { root, project, sdk, out: work + "/next", }
  errdefer @async.protect_from_cancel(() => {
    if !@fs.exists(work + "/previous") {
      @fs.remove(work, recursive=true, allow_missing=true)
    }
  })
  let staged = match target {
    "web" => build.web(minify~)
    "macos" | "ios" => build.apple(mac=target == "macos", device~)
    "android" => build.android(abis, release~, benchmark~)
    _ => fail("unsupported UI project target " + target)
  }
  @async.protect_from_cancel(() => build.publish(out, variant))
  let artifact = out + "/" + @lib.base_name(staged)
  @fs.remove(work, recursive=true)
  let report : Map[String, Json] = {
    "target": Json(target),
    "variant": Json(variant),
    "id": Json(if benchmark { project.id + ".benchmark" } else { project.id }),
    "slice": Json(project.slice),
    "artifact": Json(artifact),
  }
  if target == "web" {
    report["minified"] = Json(minify)
  }
  if target == "android" && (release || benchmark) {
    report["mapping"] = Json(artifact + ".mapping.txt")
    report["native_symbols"] = Json(artifact + ".symbols.zip")
  }
  println(Json::object(report).stringify())
}

///|
async fn AppBuild::publish(
  self : AppBuild,
  dest : String,
  variant : String,
) -> Unit {
  let names = @fs.readdir(self.out, sort=true)
  let marker = ".dengui-" + variant + ".json"
  fn manifest(files : Array[String]) -> String {
    Json::object({
      "version": 1,
      "app": Json(self.project.id),
      "files": Json(files),
    }).stringify() +
    "\n"
  }
  let record = manifest(names)
  let previous = dest + "/.dengui-staging/previous"
  let old = dest + "/" + marker
  let prior = if @fs.exists(old) &&
    @fs.kind(old, follow_symlink=false) == Regular {
    @fs.read_text(old)
  } else {
    ""
  }
  let previous_files = if prior == record {
    names.copy()
  } else if (variant == "android-release" || variant == "android-benchmark") &&
    names is [apk, map, ..] &&
    map == apk + ".mapping.txt" {
    if prior == manifest([apk]) {
      [apk]
    } else if prior == manifest([apk, map]) {
      [apk, map]
    } else {
      []
    }
  } else {
    []
  }
  names.push(marker)
  for name in names {
    let path = dest + "/" + name
    let owned = if name == marker {
      !previous_files.is_empty()
    } else {
      previous_files.contains(name)
    }
    require(
      !@fs.exists(path) ||
      (
        owned &&
        (
          name == marker ||
          @fs.kind(path, follow_symlink=false) ==
          @fs.kind(self.out + "/" + name)
        )
      ),
      "refusing to replace unmanaged output " +
      path +
      ". Choose a clean directory with --out",
    )
  }
  @fs.write_text(self.out + "/" + marker, record, create_mode=CreateNew)
  let moved : Array[String] = []
  let installed : Array[String] = []
  @fs.mkdir(previous)
  errdefer @async.protect_from_cancel(() => {
    for name in installed {
      @fs.rename(dest + "/" + name, self.out + "/" + name, replace=false)
    }
    for name in moved {
      @fs.rename(previous + "/" + name, dest + "/" + name, replace=false)
    }
    @fs.remove(previous)
  })
  for name in names {
    let path = dest + "/" + name
    if @fs.exists(path) {
      @fs.rename(path, previous + "/" + name, replace=false)
      moved.push(name)
    }
    @fs.rename(self.out + "/" + name, path, replace=false)
    installed.push(name)
  }
}
