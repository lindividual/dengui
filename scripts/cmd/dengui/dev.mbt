///|
#derive(Eq)
priv enum DevChangeKind {
  Ignore
  SlotsOnly
  Rebuild
}

///|
priv struct DevState {
  app_name : String
  slice : String
  is_v3 : Bool
  mut rev : Int32
  mut seq : Int32
  mut building : Bool
  mut error : String?
  mut duration_ms : Int64
  cond : @cond_var.Cond
}

///|
priv struct DevBuilder {
  root : String
  sdk : String
  project : Project
  out : String
  source_path : String?
  mutex : @async.Mutex
  mut semantic_js : String?
  mut measured_js : String?
}

///|
fn DevState::new(
  app_name : String,
  slice : String,
  is_v3~ : Bool = false,
) -> DevState {
  {
    app_name,
    slice,
    is_v3,
    rev: 0,
    seq: 0,
    building: true,
    error: None,
    duration_ms: 0L,
    cond: @cond_var.Cond(),
  }
}

///|
fn DevState::mark_building(self : DevState) -> Unit {
  self.building = true
  self.seq += 1
  self.cond.broadcast()
}

///|
fn DevState::mark_ok(self : DevState, elapsed_ms : Int64) -> Unit {
  self.building = false
  self.error = None
  self.duration_ms = elapsed_ms
  self.rev += 1
  self.seq += 1
  self.cond.broadcast()
}

///|
fn DevState::mark_error(
  self : DevState,
  msg : String,
  elapsed_ms : Int64,
) -> Unit {
  self.building = false
  self.error = Some(msg)
  self.duration_ms = elapsed_ms
  self.seq += 1
  self.cond.broadcast()
}

///|
fn DevState::status_json(self : DevState) -> Json {
  Json::object({
    "ok": Json::boolean(self.error is None),
    "rev": Json::number(self.rev.to_double()),
    "building": Json::boolean(self.building),
    "duration_ms": Json::number(self.duration_ms.to_double()),
    "error": match self.error {
      Some(msg) => Json::string(msg)
      None => Json::null()
    },
    "app": Json::string(self.app_name),
    "slice": Json::string(self.slice),
  })
}

///|
fn strip_query(path : String) -> String {
  match path.find("?") {
    Some(idx) => path[:idx].to_owned()
    None => path
  }
}

///|
fn safe_static_name(raw_path : String) -> String? {
  let clean = strip_query(raw_path)
  if !clean.has_prefix("/") || clean.length() <= 1 {
    return None
  }
  let name = clean[1:].to_owned()
  if name == "" ||
    name.has_prefix(".") ||
    name.contains("/") ||
    name.contains("\\") ||
    name.contains("..") {
    return None
  }
  Some(name)
}

///|
fn dev_content_type(filename : String) -> String {
  if filename.has_suffix(".html") {
    "text/html; charset=utf-8"
  } else if filename.has_suffix(".js") || filename.has_suffix(".mjs") {
    "application/javascript; charset=utf-8"
  } else if filename.has_suffix(".css") {
    "text/css; charset=utf-8"
  } else if filename.has_suffix(".json") {
    "application/json; charset=utf-8"
  } else if filename.has_suffix(".svg") {
    "image/svg+xml"
  } else if filename.has_suffix(".png") {
    "image/png"
  } else {
    "application/octet-stream"
  }
}

///|
fn is_dev_ignored_path(path : String) -> Bool {
  let norm = path.replace_all(old="\\", new="/")
  for segment in norm.split("/") {
    if segment == "_build" ||
      segment == ".mooncakes" ||
      segment == "dist" ||
      segment == ".git" ||
      segment == "node_modules" ||
      segment == ".DS_Store" {
      return true
    }
  }
  false
}

///|
fn same_rel_or_base(event_path : String, target : String) -> Bool {
  let norm = event_path.replace_all(old="\\", new="/")
  norm == target || norm.has_suffix("/" + target)
}

///|
fn classify_dev_change(
  events : Array[@fs.FsEvent],
  source_file~ : String?,
  web_slots~ : String?,
) -> DevChangeKind {
  let mut kind = Ignore
  for ev in events {
    let paths = match ev {
      Modify(p) | Create(p) | Remove(p) => [p]
      Rename(old~, new~) => [old, new]
    }
    for p in paths {
      if is_dev_ignored_path(p) {
        continue
      }
      match source_file {
        Some(src) =>
          if same_rel_or_base(p, @lib.base_name(src)) || p == src {
            return Rebuild
          } else {
            continue
          }
        None => ()
      }
      if web_slots is Some(rel) && same_rel_or_base(p, rel) {
        if kind == Ignore {
          kind = SlotsOnly
        }
        continue
      }
      if p.has_suffix(".mbt") ||
        p.has_suffix("moon.pkg") ||
        p.has_suffix("moon.mod") ||
        p.has_suffix("dengui.json") ||
        p.has_suffix(".json") {
        return Rebuild
      }
    }
  }
  kind
}

///|
fn dev_index_html(state : DevState) -> String {
  let title = escape_markup(state.app_name)
  let slice = escape_markup(state.slice)
  if state.is_v3 {
    return (
      #|<!doctype html>
      $|<html data-dengui-rev="\{state.rev}"><head>
      #|<meta charset="utf-8">
      #|<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
      #|<meta name="color-scheme" content="light dark">
      $|<title>\{title} (Dengui V3 Dev)</title>
      #|<style>* { box-sizing: border-box; } body { margin: 0; font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui, sans-serif; }</style>
      #|<link rel="modulepreload" href="./bundle.js">
      #|<link rel="modulepreload" href="./deng-primitive-tree.js">
      #|</head><body>
      $|<main data-deng-v3 data-slice="\{slice}"></main>
      #|<script type="module" src="./app.js"></script>
      #|<script type="module" src="/__dengui/dev-client.js"></script>
      #|</body></html>
      #|
    )
  }
  (
    #|<!doctype html>
    $|<html data-dengui-rev="\{state.rev}"><head>
    #|<meta charset="utf-8">
    #|<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
    #|<meta name="color-scheme" content="light dark">
    $|<title>\{title} (Dengui Dev)</title>
    #|<style>body { margin: 0 }</style>
    #|<link rel="modulepreload" href="./bundle.js">
    #|<link rel="modulepreload" href="./deng-semantic.js">
    #|<link rel="stylesheet" href="./deng-semantic.css">
    #|</head><body>
    $|<main data-slice="\{slice}" data-du-viewport></main>
    #|<script type="module" src="./app.js"></script>
    #|<script type="module" src="/__dengui/dev-client.js"></script>
    #|</body></html>
    #|
  )
}

///|
fn dev_client_js() -> String {
  (
    #|const style = document.createElement('style');
    #|style.textContent = `
    #|  #dengui-dev-pill {
    #|    position: fixed; right: 14px; bottom: 14px; z-index: 99998;
    #|    padding: 6px 12px; border-radius: 999px; font: 12px/1.3 ui-monospace, monospace;
    #|    background: rgba(17, 24, 39, 0.88); color: #f9fafb; backdrop-filter: blur(10px);
    #|    border: 1px solid rgba(255,255,255,0.14); box-shadow: 0 8px 20px rgba(0,0,0,0.28);
    #|    display: none; pointer-events: none;
    #|  }
    #|  #dengui-dev-overlay {
    #|    position: fixed; inset: 0; z-index: 99999; padding: 24px; overflow: auto;
    #|    background: rgba(10, 14, 23, 0.92); color: #fecaca; backdrop-filter: blur(14px);
    #|    font: 13px/1.55 ui-monospace, SFMono-Regular, Menlo, monospace; display: none;
    #|  }
    #|  #dengui-dev-overlay .card {
    #|    max-width: 860px; margin: 24px auto; padding: 20px 22px; border-radius: 14px;
    #|    background: #111827; border: 1px solid #ef4444; box-shadow: 0 24px 60px rgba(0,0,0,0.5);
    #|  }
    #|  #dengui-dev-overlay header {
    #|    display: flex; justify-content: space-between; align-items: center; margin-bottom: 12px;
    #|    color: #fca5a5; font-weight: 700; font-size: 15px;
    #|  }
    #|  #dengui-dev-overlay pre {
    #|    white-space: pre-wrap; word-break: break-word; margin: 0; color: #f3f4f6;
    #|  }
    #|  #dengui-dev-overlay button {
    #|    background: #1f2937; color: #f9fafb; border: 1px solid #374151;
    #|    border-radius: 8px; padding: 4px 10px; cursor: pointer; font: inherit;
    #|  }
    #|`;
    #|document.head.append(style);
    #|const pill = document.createElement('div');
    #|pill.id = 'dengui-dev-pill';
    #|const overlay = document.createElement('div');
    #|overlay.id = 'dengui-dev-overlay';
    #|overlay.innerHTML = '<div class="card"><header><span>Dengui Build Error</span><button type="button">Dismiss</button></header><pre></pre></div>';
    #|overlay.querySelector('button').addEventListener('click', () => { overlay.style.display = 'none'; });
    #|document.body.append(pill, overlay);
    #|
    #|const pageRev = Number(document.documentElement.dataset.denguiRev);
    #|const es = new EventSource('/__dengui/events');
    #|function onBuilt(e) {
    #|  if (JSON.parse(e.data).rev !== pageRev) {
    #|    es.close();
    #|    location.reload();
    #|    return;
    #|  }
    #|  pill.style.display = 'none';
    #|  overlay.style.display = 'none';
    #|}
    #|es.addEventListener('ready', onBuilt);
    #|es.addEventListener('reload', onBuilt);
    #|es.addEventListener('building', () => {
    #|  pill.textContent = 'Dengui: Rebuilding...';
    #|  pill.style.display = 'block';
    #|});
    #|es.addEventListener('error', (e) => {
    #|  if (!e.data) {
    #|    pill.textContent = 'Dengui: Reconnecting...';
    #|    pill.style.display = 'block';
    #|    return;
    #|  }
    #|  const data = JSON.parse(e.data);
    #|  pill.textContent = 'Dengui: Build Error';
    #|  pill.style.display = 'block';
    #|  overlay.querySelector('pre').textContent = data.error || 'Unknown build error';
    #|  overlay.style.display = 'block';
    #|});
    #|
  )
}

///|
fn v3_dev_app_entry_script(has_slots : Bool) -> String {
  if has_slots {
    return (
      #|import * as bundle from './bundle.js';
      #|import { mountV3App } from './deng-v3-host.js';
      #|import { auditGeometry } from './deng-geometry-audit.js';
      #|import { mountCustomSlot } from './slots.js';
      #|
      #|const root = document.querySelector('main[data-deng-v3]');
      #|export const app = mountV3App(root, bundle, { onCustomSlot: mountCustomSlot });
      #|window.__denguiAudit = () => auditGeometry(root);
      #|export function destroy() { app.dispose(); }
      #|
    )
  }
  (
    #|import * as bundle from './bundle.js';
    #|import { mountV3App } from './deng-v3-host.js';
    #|import { auditGeometry } from './deng-geometry-audit.js';
    #|
    #|const root = document.querySelector('main[data-deng-v3]');
    #|export const app = mountV3App(root, bundle);
    #|window.__denguiAudit = () => auditGeometry(root);
    #|export function destroy() { app.dispose(); }
    #|
  )
}

///|
async fn DevBuilder::init_sdk_assets(self : DevBuilder) -> Unit {
  let host = self.sdk + "/hosts/web/"
  @fs.mkdir(self.out, recursive=true, allow_existing=true)
  if self.project.is_v3() {
    for
      name in [
        "deng-wire-v3-protocol.generated.js", "deng-primitive-tree.js", "deng-core.js",
        "deng-v3-host.js", "deng-geometry-audit.js",
      ] {
      @fs.write_text(self.out + "/" + name, @fs.read_text(host + name))
    }
    return
  }
  for
    name in [
      "deng-core.js", "deng-semantic-protocol.generated.js", "deng-keyed.js", "deng-icons.js",
      "deng-graphic.js", "deng-composition.js", "deng-navigation.mjs", "deng-semantic-models.js",
      "deng-semantic-controls.js", "deng-semantic.js", "deng-semantic.css",
    ] {
    @fs.write_text(self.out + "/" + name, @fs.read_text(host + name))
  }
  if self.project.linked_web != Some(true) {
    let sem_path = web_artifact(self.sdk, "hosts/web/semantic", release=true)
    let meas_path = web_artifact(self.sdk, "hosts/web/measured", release=true)
    self.semantic_js = Some(@fs.read_text(sem_path))
    self.measured_js = Some(@fs.read_text(meas_path))
    @fs.write_text(self.out + "/semantic.js", self.semantic_js.unwrap())
    @fs.write_text(self.out + "/measured.js", self.measured_js.unwrap())
  }
}

///|
async fn DevBuilder::sync_web_entry(
  self : DevBuilder,
  bundle_source : String,
) -> Bool {
  if self.project.is_v3() {
    let has_slots = match self.project.web_slots {
      Some(rel) => {
        let slot_src = @fs.read_text(self.root + "/" + rel)
        @fs.write_text(self.out + "/slots.js", slot_src)
        true
      }
      None => false
    }
    @fs.write_text(self.out + "/app.js", v3_dev_app_entry_script(has_slots))
    return true
  }
  let linked = self.project.linked_web == Some(true)
  if linked {
    let from = "import { deng_web_host } from './bundle.js';\n"
    let ok = bundle_source.contains("deng_web_host")
    if !ok {
      return false
    }
    @fs.write_text(
      self.out + "/semantic.js",
      from +
      "export const { createSession, clearScreen, presentScreen, uiCommand, uiRowCommand, uiRowsCommand } = deng_web_host();\n",
    )
    @fs.write_text(
      self.out + "/measured.js",
      from +
      "export const { newIndex, measure, anchor, anchorAt, restore, windowFor } = deng_web_host();\n",
    )
  }
  let has_slots = match self.project.web_slots {
    Some(rel) => {
      let slot_src = @fs.read_text(self.root + "/" + rel)
      @fs.write_text(self.out + "/slots.js", slot_src)
      true
    }
    None => false
  }
  @fs.write_text(self.out + "/app.js", web_app_entry_script(has_slots))
  true
}

///|
async fn DevBuilder::rebuild(
  self : DevBuilder,
  slots_only~ : Bool = false,
) -> Result[Int64, String] {
  self.mutex.acquire()
  defer self.mutex.release()
  let started = @async.now()
  if slots_only && self.source_path is None {
    if self.project.web_slots is Some(rel) {
      let text = @fs.read_text(self.root + "/" + rel) catch {
        e => return Err("failed reading web_slots \{rel}: \{e}")
      }
      @fs.write_text(self.out + "/slots.js", text)
      return Ok(@async.now() - started)
    }
  }
  if self.source_path is Some(src) {
    let next_src = @fs.read_text(src) catch {
      e => return Err("failed reading \{src}: \{e}")
    }
    guard !next_src.trim().is_empty() else {
      return Err("empty MoonBit source: " + src)
    }
    @fs.write_text(self.root + "/client/client.mbt", next_src)
  }
  let res = @process.run(
    "moon",
    ["build", "--target", "js", "--output-json", self.project.entry],
    cwd=self.root,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=fn(_) { true },
  )
  let stdout = res.stdout_text()
  let stderr = res.stderr_text()
  if res.exit_code != 0 {
    let diag = (stderr + "\n" + stdout).trim().to_owned()
    return Err(
      if diag == "" {
        "moon build failed with exit code \{res.exit_code}"
      } else {
        diag
      },
    )
  }
  let mut artifact = ""
  for line in stdout.split("\n") {
    let item = @json.parse(line.to_owned()) catch { _ => continue }
    if item
      is {
        "$message_type": "artifact",
        "target_backend": "js",
        "path": String(path),
        ..
      } {
      artifact = path
    }
  }
  if artifact == "" {
    return Err("missing JS artifact for " + self.project.entry)
  }
  let bundle_source = @fs.read_text(artifact)
  if !self.sync_web_entry(bundle_source) {
    return Err(
      "linked_web requires the deng_web_host export. Update the app entry or set linked_web to false.",
    )
  }
  @fs.write_text(self.out + "/bundle.js", bundle_source)
  Ok(@async.now() - started)
}

///|
fn no_store_headers(
  content_type : String,
) -> Map[@http.CaseInsensitiveString, String] {
  Map::from_array([
    (@http.CaseInsensitiveString("Content-Type"), content_type),
    (@http.CaseInsensitiveString("Cache-Control"), "no-store, max-age=0"),
  ])
}

///|
async fn handle_dev_request(
  dev_dir : String,
  state : DevState,
  req : @http.RequestHeader,
  conn : @http.ServerConnection,
) -> Unit {
  let clean = strip_query(req.path)
  if clean == "/" || clean == "/index.html" || clean == "/preview.html" {
    let body = dev_index_html(state)
    conn.send_response(
      200,
      "OK",
      extra_headers=no_store_headers("text/html; charset=utf-8"),
    )
    conn.write(@utf8.encode(body))
    conn.end_response()
    return
  }
  if clean == "/__dengui/status" {
    let body = state.status_json().stringify()
    conn.send_response(
      200,
      "OK",
      extra_headers=no_store_headers("application/json; charset=utf-8"),
    )
    conn.write(@utf8.encode(body))
    conn.end_response()
    return
  }
  if clean == "/__dengui/dev-client.js" {
    let body = dev_client_js()
    conn.send_response(
      200,
      "OK",
      extra_headers=no_store_headers("application/javascript; charset=utf-8"),
    )
    conn.write(@utf8.encode(body))
    conn.end_response()
    return
  }
  if clean == "/__dengui/events" {
    let headers : Map[@http.CaseInsensitiveString, String] = Map::from_array([
      (
        @http.CaseInsensitiveString("Content-Type"),
        "text/event-stream; charset=utf-8",
      ),
      (@http.CaseInsensitiveString("Cache-Control"), "no-cache, no-store"),
      (@http.CaseInsensitiveString("Connection"), "keep-alive"),
    ])
    conn.send_response(200, "OK", extra_headers=headers)
    fn sse_frame(event_name : String, payload : Json) -> Bytes {
      @utf8.encode(
        "event: " + event_name + "\ndata: " + payload.stringify() + "\n\n",
      )
    }
    let mut seen_seq = -1
    let mut seen_rev = state.rev
    while true {
      while state.seq == seen_seq {
        state.cond.wait()
      }
      seen_seq = state.seq
      let frame = if state.building {
        sse_frame("building", { "rev": Json(state.rev) })
      } else if state.error is Some(err) {
        sse_frame("error", { "rev": Json(state.rev), "error": Json(err) })
      } else {
        let ev = if state.rev != seen_rev { "reload" } else { "ready" }
        seen_rev = state.rev
        sse_frame(ev, {
          "rev": Json(state.rev),
          "duration_ms": Json(state.duration_ms.to_double()),
        })
      }
      conn.write(frame)
      conn.flush_partial_data()
    }
  }
  match safe_static_name(clean) {
    Some(name) => {
      let full = dev_dir + "/" + name
      if @fs.exists(full) && @fs.kind(full, follow_symlink=false) == Regular {
        let data = @fs.read_binary(full)
        conn.send_response(
          200,
          "OK",
          extra_headers=no_store_headers(dev_content_type(name)),
        )
        conn.write(data)
        conn.end_response()
        return
      }
    }
    None => ()
  }
  conn.send_response(
    404,
    "Not Found",
    extra_headers=no_store_headers("text/plain; charset=utf-8"),
  )
  conn.write(@utf8.encode("Not Found"))
  conn.end_response()
}

///|
async fn perform_dev_build(
  builder : DevBuilder,
  state : DevState,
  slots_only~ : Bool = false,
) -> Unit {
  let fast = slots_only && state.rev > 0 && state.error is None
  state.mark_building()
  let result = builder.rebuild(slots_only=fast) catch {
    e => Err("dev build failed: \{e}")
  }
  match result {
    Ok(ms) => {
      state.mark_ok(ms)
      let tag = if fast { "slots" } else { "js" }
      println("dengui dev: rebuilt (\{tag}) in \{ms} ms (rev \{state.rev})")
    }
    Err(msg) => {
      state.mark_error(msg, 0L)
      println("dengui dev: build error:\n\{msg}")
    }
  }
}

///|
async fn run_dev_watcher(
  watch_dir : String,
  builder : DevBuilder,
  state : DevState,
) -> Unit {
  let watcher = @fs.Watcher(
    watch_dir,
    debounce_timeout=120,
    max_debounce_delay=400,
    report_child_event=true,
    report_event_on_init=false,
    ignored_paths=is_dev_ignored_path,
  )
  defer watcher.close()
  while true {
    let events = watcher.wait()
    match
      classify_dev_change(
        events,
        source_file=builder.source_path,
        web_slots=builder.project.web_slots,
      ) {
      Ignore => continue
      SlotsOnly => perform_dev_build(builder, state, slots_only=true)
      Rebuild => perform_dev_build(builder, state, slots_only=false)
    }
  }
}

///|
fn parse_dev_port(raw : String) -> UInt16 raise {
  if raw == "" {
    return (4173 : Int32).to_uint16()
  }
  guard (@string.parse_int(raw) catch { _ => -1 }) is port_n &&
    port_n >= 0 &&
    port_n <= 65535 else {
    fail("expected TCP port in 0..65535, got " + raw)
  }
  port_n.to_uint16()
}

///|
fn dev_server_url(host : String, addr : @socket.Addr) -> String {
  let rendered = addr.to_string()
  let port = match rendered.rev_find(":") {
    Some(idx) => rendered[idx + 1:].to_owned()
    None => rendered
  }
  "http://\{host}:\{port}"
}

///|
async fn open_dev_browser(url : String) -> Unit {
  let (cmd, args) = if @fs.exists("/usr/bin/open") {
    ("/usr/bin/open", [url])
  } else {
    ("xdg-open", [url])
  }
  ignore(
    @process.run(cmd, args, stdout=Discard, stderr=Discard, accepted_exit_code=fn(
      _,
    ) {
      true
    }),
  )
}

///|
async fn run_dev(matches : @argparse.Matches) -> Unit {
  let cwd = @env.current_dir().unwrap_or(".")
  let host = match opt_value(matches, "host") {
    "" => "127.0.0.1"
    h => h
  }
  let port = parse_dev_port(opt_value(matches, "port"))
  let open_browser = flag_set(matches, "open")
  let sdk = resolve_dengui_dir(cwd, opt_value(matches, "dengui-dir"))
  let source_raw = opt_value(matches, "source")
  let source_path = if source_raw == "" {
    None
  } else {
    Some(@fs.realpath(@lib.resolve_path(cwd, source_raw)))
  }
  let input = project_input(cwd, matches)
  defer @async.protect_from_cancel(() => input.close())
  let out = @fs.realpath(@fs.tmpdir(prefix="dengui-dev-out"))
  defer @async.protect_from_cancel(() => {
    @fs.remove(out, recursive=true, allow_missing=true)
  })
  let builder : DevBuilder = {
    root: input.root,
    sdk,
    project: input.project,
    out,
    source_path,
    mutex: @async.Mutex(),
    semantic_js: None,
    measured_js: None,
  }
  builder.init_sdk_assets()
  let state = DevState::new(
    input.project.name,
    input.project.slice,
    is_v3=input.project.is_v3(),
  )
  perform_dev_build(builder, state)
  let watch_dir = match source_path {
    Some(src) => parent_dir(src)
    None => input.root
  }
  let addr = @socket.Addr::resolve(host, port~)
  let server = @http.Server(addr, reuse_addr=true)
  let url = dev_server_url(host, server.local_addr())
  println("Dengui dev server listening at \{url} (watching \{watch_dir})")
  if open_browser {
    open_dev_browser(url)
  }
  @async.with_task_group(group => {
    group.spawn_bg(() => {
      server.run_forever(
        (req, conn) => handle_dev_request(out, state, req, conn),
        allow_failure=true,
        max_connections=64,
      )
    })
    group.spawn_bg(() => run_dev_watcher(watch_dir, builder, state))
  })
}
