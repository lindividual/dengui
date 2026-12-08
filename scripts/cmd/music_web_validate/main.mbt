///|
using @lib {
  array_field,
  bool_field,
  connect_cdp,
  field,
  free_port,
  num_field,
  require,
  string_field,
}

///|
fn one_value(matches : @argparse.Matches, name : String) -> String {
  match matches.values.get(name) {
    Some(values) if values.length() > 0 => values[0]
    _ => ""
  }
}

///|
fn close_enough(a : Double, b : Double, tolerance : Double) -> Bool {
  let diff = a - b
  let magnitude = if diff < 0.0 { -diff } else { diff }
  magnitude <= tolerance
}

///|
fn json_text(json : Json) -> String {
  match json {
    String(s) => s
    _ => ""
  }
}

///|
fn json_string(value : Json) -> String {
  match value {
    String(s) => s
    _ => ""
  }
}

///|
fn string_array_field(json : Json, key : String) -> Array[String] {
  array_field(json, key).map(json_string)
}

///|
fn json_number(value : Json) -> Double {
  match value {
    Number(n, ..) => n
    _ => 0.0
  }
}

///|
fn number_array_field(json : Json, key : String) -> Array[Double] {
  array_field(json, key).map(json_number)
}

///|
fn contains_string(values : Array[String], wanted : String) -> Bool {
  for value in values {
    if value == wanted {
      return true
    }
  }
  false
}

///|
fn metrics_expression() -> String {
  "(()=>{" +
  "const scroll=document.querySelector('[data-testid=\"music.playlist.scroll\"]');" +
  "if(!scroll)return {missing:true};" +
  "const rows=[...scroll.querySelectorAll('[data-testid^=\"music.track.\"]')];" +
  "const expected=['music.root','music.sidebar','music.library.title','music.playlist','music.playlist.scroll','music.main','music.title','music.artist','music.controls','music.playpause'];" +
  "const automation={};" +
  "for(const id of expected){automation[id]=!!document.querySelector('[data-testid=\"'+id+'\"]');}" +
  "return {" +
  "missing:false," +
  "scrollTop:scroll.scrollTop," +
  "clientHeight:scroll.clientHeight," +
  "scrollHeight:scroll.scrollHeight," +
  "rowCount:rows.length," +
  "rowIds:rows.map(row=>row.getAttribute('data-testid'))," +
  "rowIndexes:rows.map(row=>Number(row.getAttribute('data-testid').slice('music.track.'.length)))," +
  "slotTops:rows.map(row=>row.parentElement.getBoundingClientRect().top-scroll.firstElementChild.getBoundingClientRect().top)," +
  "slotHeights:rows.map(row=>row.parentElement.getBoundingClientRect().height)," +
  "rowTexts:rows.map(row=>row.textContent)," +
  "innerWidth:window.innerWidth," +
  "innerHeight:window.innerHeight," +
  "automation" +
  "};" +
  "})()"
}

///|
fn center_expression(test_id : String) -> String {
  "(()=>{" +
  "const el=document.querySelector('[data-testid=\"" +
  test_id +
  "\"]');" +
  "if(!el)return {missing:true};" +
  "const rect=el.getBoundingClientRect();" +
  "return {missing:false,x:rect.x+rect.width/2,y:rect.y+rect.height/2};" +
  "})()"
}

///|
fn mark_keyed_row_expression() -> String {
  "(()=>{" +
  "const row=document.querySelector('[data-testid=\"music.track.5\"]');" +
  "if(!row||!row.parentElement)return false;" +
  "row.__musicValidationKeyMark='track5';" +
  "row.parentElement.__musicValidationSlotMark='slot5';" +
  "return true;" +
  "})()"
}

///|
fn keyed_row_expression() -> String {
  "(()=>{" +
  "const row=document.querySelector('[data-testid=\"music.track.5\"]');" +
  "if(!row||!row.parentElement)return {missing:true};" +
  "return {" +
  "missing:false," +
  "rowMarked:row.__musicValidationKeyMark==='track5'," +
  "slotMarked:row.parentElement.__musicValidationSlotMark==='slot5'" +
  "};" +
  "})()"
}

///|
async fn read_metrics(client : @lib.CdpClient) -> Json {
  client.evaluate(metrics_expression())
}

///|
async fn read_state(client : @lib.CdpClient) -> Json {
  let value = client.evaluate(
    "import('./bundle.js').then(m=>m.deng_state?m.deng_state():'{\"error\":\"missing deng_state\"}')",
    await_promise=true,
  )
  @json.parse(json_text(value)) catch {
    err => fail("bad music state: \{err}")
  }
}

///|
async fn wait_tcp_port(port : Int32, label : String) -> Unit {
  let deadline = @async.now() + 10000L
  while @async.now() < deadline {
    let result = try
      @socket.Tcp::connect_to_host(
        "127.0.0.1",
        port=port.to_uint16(),
        protocol=@socket.IpProtocolPreference::OnlyV4,
      )
    catch {
      _ => None
    } noraise {
      conn => Some(conn)
    }
    match result {
      Some(conn) => {
        conn.close()
        return
      }
      None => @async.sleep(100)
    }
  }
  fail("timed out waiting for \{label} on port \{port}")
}

///|
async fn connect_cdp_retry(port : Int32) -> @lib.CdpClient {
  let deadline = @async.now() + 10000L
  while @async.now() < deadline {
    let result = try connect_cdp(port) catch {
      _ => None
    } noraise {
      client => Some(client)
    }
    match result {
      Some(client) => return client
      None => @async.sleep(150)
    }
  }
  fail("timed out connecting to Chrome DevTools port \{port}")
}

///|
async fn wait_viewport_sync(
  client : @lib.CdpClient,
  label : String,
) -> (Json, Json) {
  let deadline = @async.now() + 6000L
  while @async.now() < deadline {
    let metrics = read_metrics(client)
    if !bool_field(metrics, "missing") && num_field(metrics, "rowCount") > 0.0 {
      let state = read_state(client)
      if close_enough(
          num_field(state, "playlist_viewport_height"),
          num_field(metrics, "clientHeight"),
          0.6,
        ) {
        return (state, metrics)
      }
    }
    @async.sleep(150)
  }
  fail("viewport fact did not settle to DOM clientHeight for \{label}")
}

///|
async fn wait_scroll_sync(
  client : @lib.CdpClient,
  minimum_offset : Double,
) -> (Json, Json) {
  let deadline = @async.now() + 6000L
  while @async.now() < deadline {
    let state = read_state(client)
    let metrics = read_metrics(client)
    if num_field(metrics, "scrollTop") >= minimum_offset &&
      close_enough(
        num_field(state, "playlist_scroll_offset"),
        num_field(metrics, "scrollTop"),
        1.0,
      ) {
      return (state, metrics)
    }
    @async.sleep(150)
  }
  fail("music playlist scroll state did not settle to DOM scrollTop")
}

///|
async fn wait_current_track(client : @lib.CdpClient, id : Double) -> Json {
  let deadline = @async.now() + 4000L
  while @async.now() < deadline {
    let state = read_state(client)
    if close_enough(num_field(state, "current_id"), id, 0.1) {
      return state
    }
    @async.sleep(120)
  }
  fail("music track click did not select track id \{id}")
}

///|
async fn mouse_click(client : @lib.CdpClient, x : Double, y : Double) -> Unit {
  ignore(
    client.cmd(
      "Input.dispatchMouseEvent",
      Json::object({
        "type": "mouseMoved",
        "x": x,
        "y": y,
        "button": "none",
        "clickCount": 0.0,
      }),
    ),
  )
  ignore(
    client.cmd(
      "Input.dispatchMouseEvent",
      Json::object({
        "type": "mousePressed",
        "x": x,
        "y": y,
        "button": "left",
        "buttons": 1.0,
        "clickCount": 1.0,
      }),
    ),
  )
  ignore(
    client.cmd(
      "Input.dispatchMouseEvent",
      Json::object({
        "type": "mouseReleased",
        "x": x,
        "y": y,
        "button": "left",
        "buttons": 0.0,
        "clickCount": 1.0,
      }),
    ),
  )
}

///|
async fn choose_chrome(configured : String) -> String {
  if configured != "" {
    require(
      @fs.exists(configured),
      "configured Chrome binary is missing: \{configured}",
    )
    return configured
  }
  match @env.get_env_var("CHROME_BIN") {
    Some(path) if path != "" => {
      require(@fs.exists(path), "CHROME_BIN is missing: \{path}")
      return path
    }
    _ => ()
  }
  let candidates = [
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "/Applications/Chromium.app/Contents/MacOS/Chromium",
    "/usr/bin/google-chrome", "/usr/bin/google-chrome-stable", "/usr/bin/chromium",
    "/usr/bin/chromium-browser",
  ]
  for candidate in candidates {
    if @fs.exists(candidate) {
      return candidate
    }
  }
  fail("no Chrome/Chromium binary found; set CHROME_BIN or pass --chrome")
}

///|
async fn copy_file(source : String, destination : String) -> Unit {
  @fs.write_binary(
    destination,
    @fs.read_binary(source),
    create_mode=@fs.CreateMode::CreateOrTruncate,
  )
}

///|
async fn assemble_site(root : String, site_dir : String) -> Unit {
  @fs.mkdir(site_dir, recursive=true, allow_existing=true)
  copy_file(
    root + "/_build/js/debug/build/demos/music/dom/dom.js",
    site_dir + "/bundle.js",
  )
  copy_file(root + "/webdom/dengui-dom.js", site_dir + "/dengui-dom.js")
  let html = "<!doctype html>\n" +
    "<html lang=\"en\">\n" +
    "<head>\n" +
    "<meta charset=\"utf-8\">\n" +
    "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1, user-scalable=no\">\n" +
    "<link rel=\"icon\" href=\"data:,\">\n" +
    "<title>dengui music dom validation</title>\n" +
    "<style>" +
    "html,body{margin:0;height:100%;overflow:hidden;background:#f5f5f7}" +
    "#app{position:fixed;inset:0;display:flex;flex-direction:column}" +
    "</style>\n" +
    "</head>\n" +
    "<body><div id=\"app\"></div><script type=\"module\" src=\"./dengui-dom.js\"></script></body>\n" +
    "</html>\n"
  @fs.write_text(
    site_dir + "/index.html",
    html,
    create_mode=@fs.CreateMode::CreateOrTruncate,
  )
}

///|
async fn build_music_dom(root : String) -> Unit {
  ignore(
    @process.run(
      "moon",
      ["build", "--target", "js", "demos/music/dom"],
      stdout=Inherit,
      stderr=Inherit,
      cwd=root,
      accepted_exit_code=code => code == 0,
    ),
  )
  require(
    @fs.exists(root + "/_build/js/debug/build/demos/music/dom/dom.js"),
    "music DOM bundle was not produced by moon build --target js",
  )
}

///|
fn require_automation_surface(metrics : Json, label : String) -> Unit raise {
  let automation = field(metrics, "automation")
  for
    id in [
      "music.root", "music.sidebar", "music.library.title", "music.playlist", "music.playlist.scroll",
      "music.main", "music.title", "music.artist", "music.controls", "music.playpause",
    ] {
    require(
      bool_field(automation, id),
      "\{label}: product automation id missing from real DOM: \{id}",
    )
  }
}

///|
fn require_bounded_rows(metrics : Json, label : String) -> Unit raise {
  let rows = num_field(metrics, "rowCount")
  require(
    rows >= 6.0 && rows < 30.0,
    "\{label}: virtual playlist materialization is not bounded (rows=\{rows})",
  )
  require(
    close_enough(num_field(metrics, "scrollHeight"), 6000.0, 1.0),
    "\{label}: virtual playlist lost the 120-row fixed-pitch scroll extent: \{metrics.stringify()}",
  )
}

///|
fn require_fixed_pitch_geometry(metrics : Json, label : String) -> Unit raise {
  let indexes = number_array_field(metrics, "rowIndexes")
  let tops = number_array_field(metrics, "slotTops")
  let heights = number_array_field(metrics, "slotHeights")
  require(
    indexes.length() == tops.length() && indexes.length() == heights.length(),
    "\{label}: fixed-pitch geometry arrays are incomplete: \{metrics.stringify()}",
  )
  for i, index in indexes {
    require(
      close_enough(tops[i], index * 50.0, 0.75),
      "\{label}: playlist row \{index} is not at its fixed-pitch slot top (top=\{tops[i]})",
    )
    require(
      close_enough(heights[i], 50.0, 0.75),
      "\{label}: playlist row \{index} does not have the fixed 50px slot pitch (height=\{heights[i]})",
    )
  }
}

///|
async fn capture_screenshot(
  client : @lib.CdpClient,
  destination : String,
) -> Unit {
  let shot = client.cmd(
    "Page.captureScreenshot",
    Json::object({ "format": "png" }),
  )
  let data = string_field(shot, "data")
  require(data != "", "Chrome returned no screenshot data")
  @fs.write_binary(
    destination,
    @base64.decode_lossy(data),
    create_mode=@fs.CreateMode::CreateOrTruncate,
  )
  require(
    @fs.file_size(destination) > 1000L,
    "music validation screenshot is unexpectedly small",
  )
}

///|
async fn validate_music_dom(
  root : String,
  artifact_dir : String,
  chrome : String,
) -> Json {
  let site_dir = artifact_dir + "/site"
  assemble_site(root, site_dir)
  let server_port = free_port()
  let debug_port = free_port()
  let server_log = artifact_dir + "/python-http.log"
  let chrome_log = artifact_dir + "/chrome.log"
  let profile = @fs.tmpdir(prefix="dengui-music-chrome-")
  let evidence = Ref::{ val: Json::null(), }
  @async.with_task_group(group => {
    let server = @process.spawn(
      group,
      "python3",
      ["-m", "http.server", server_port.to_string(), "--bind", "127.0.0.1"],
      cwd=site_dir,
      stdout=Discard,
      stderr=ToFile(server_log),
      no_wait=true,
    )
    defer server.cancel()
    wait_tcp_port(server_port, "music validation HTTP server")
    let browser = @process.spawn(
      group,
      chrome,
      [
        "--headless=new",
        "--disable-gpu",
        "--disable-dev-shm-usage",
        "--no-sandbox",
        "--no-first-run",
        "--no-default-browser-check",
        "--disable-component-update",
        "--remote-debugging-port=" + debug_port.to_string(),
        "--user-data-dir=" + profile,
        "--window-size=900,700",
        "about:blank",
      ],
      cwd=root,
      stdout=Discard,
      stderr=ToFile(chrome_log),
      no_wait=true,
    )
    defer browser.cancel()
    let client = connect_cdp_retry(debug_port)
    defer client.close()
    ignore(client.cmd("Runtime.enable", Json::object({})))
    ignore(client.cmd("Page.enable", Json::object({})))
    client.navigate("http://127.0.0.1:\{server_port}/index.html")

    let (initial_state, initial_metrics) = wait_viewport_sync(
      client, "initial layout",
    )
    require_automation_surface(initial_metrics, "initial layout")
    require_bounded_rows(initial_metrics, "initial layout")
    require_fixed_pitch_geometry(initial_metrics, "initial layout")
    require(
      num_field(initial_state, "tracks") == 120.0,
      "music library does not contain 120 tracks: \{initial_state.stringify()}",
    )
    require(
      !close_enough(
        num_field(initial_state, "playlist_viewport_height"),
        480.0,
        0.1,
      ),
      "playlist still uses the pre-layout viewport estimate instead of the browser fact: \{initial_state.stringify()}",
    )
    let initial_ids = string_array_field(initial_metrics, "rowIds")
    require(
      initial_ids.length() > 0 && initial_ids[0] == "music.track.0",
      "initial keyed window does not start at the first playlist row: \{initial_metrics.stringify()}",
    )

    let track2_center = client.evaluate(center_expression("music.track.2"))
    require(
      !bool_field(track2_center, "missing"),
      "music.track.2 is not materialized for click validation",
    )
    mouse_click(
      client,
      num_field(track2_center, "x"),
      num_field(track2_center, "y"),
    )
    let clicked_state = wait_current_track(client, 3.0)
    require(
      bool_field(clicked_state, "playing"),
      "clicking music.track.2 did not start playback: \{clicked_state.stringify()}",
    )

    let marked = client.evaluate(mark_keyed_row_expression())
    require(
      marked == Json::boolean(true),
      "music.track.5 was not materialized for keyed reuse validation",
    )

    ignore(
      client.cmd(
        "Emulation.setDeviceMetricsOverride",
        Json::object({
          "width": 760.0,
          "height": 500.0,
          "deviceScaleFactor": 1.0,
          "mobile": false,
        }),
      ),
    )
    let (resized_state, resized_metrics) = wait_viewport_sync(
      client, "760x500 resize",
    )
    require_automation_surface(resized_metrics, "resized layout")
    require_bounded_rows(resized_metrics, "resized layout")
    require_fixed_pitch_geometry(resized_metrics, "resized layout")
    require(
      num_field(resized_metrics, "clientHeight") <
      num_field(initial_metrics, "clientHeight"),
      "playlist clientHeight did not shrink after browser viewport resize: initial=\{initial_metrics.stringify()} resized=\{resized_metrics.stringify()}",
    )
    require(
      num_field(resized_metrics, "rowCount") <
      num_field(initial_metrics, "rowCount"),
      "viewport resize did not constrain the materialized playlist window: initial=\{initial_metrics.stringify()} resized=\{resized_metrics.stringify()}",
    )

    let scroll_center = client.evaluate(
      center_expression("music.playlist.scroll"),
    )
    require(
      !bool_field(scroll_center, "missing"),
      "music.playlist.scroll missing for wheel validation",
    )
    client.mouse(
      "mouseMoved",
      num_field(scroll_center, "x"),
      num_field(scroll_center, "y"),
    )
    client.mouse(
      "mouseWheel",
      num_field(scroll_center, "x"),
      num_field(scroll_center, "y"),
      delta_y=320.0,
    )
    let (scrolled_state, scrolled_metrics) = wait_scroll_sync(client, 240.0)
    require_automation_surface(scrolled_metrics, "after wheel scroll")
    require_bounded_rows(scrolled_metrics, "after wheel scroll")
    require_fixed_pitch_geometry(scrolled_metrics, "after wheel scroll")
    let scrolled_ids = string_array_field(scrolled_metrics, "rowIds")
    require(
      scrolled_ids.length() > 0 && scrolled_ids[0] != "music.track.0",
      "keyed window did not move after real wheel scrolling: \{scrolled_metrics.stringify()}",
    )
    require(
      contains_string(scrolled_ids, "music.track.5"),
      "overlap row music.track.5 is not materialized after scrolling: \{scrolled_metrics.stringify()}",
    )
    let keyed = client.evaluate(keyed_row_expression())
    require(
      !bool_field(keyed, "missing"),
      "music.track.5 disappeared before keyed reuse readback",
    )
    require(
      bool_field(keyed, "rowMarked") && bool_field(keyed, "slotMarked"),
      "overlapping playlist row/slot DOM nodes were not reused through keyed reconciliation: \{keyed.stringify()}",
    )
    require(
      num_field(scrolled_state, "playlist_scroll_offset") > 0.0,
      "model scroll offset did not move after real wheel input: \{scrolled_state.stringify()}",
    )

    let screenshot = artifact_dir + "/music-dom-after-scroll.png"
    capture_screenshot(client, screenshot)
    ignore(client.cmd("Emulation.clearDeviceMetricsOverride", Json::object({})))
    evidence.val = Json::object({
      "schema": "dengui.music_web_validate/v1",
      "backend": "webdom",
      "browser": Json::object({
        "path": chrome,
        "headless": true,
        "input": "Chrome DevTools Protocol Input.dispatchMouseEvent",
        "resize": "Chrome DevTools Protocol Emulation.setDeviceMetricsOverride",
      }),
      "initial": Json::object({
        "state": initial_state,
        "metrics": initial_metrics,
      }),
      "track_click": Json::object({
        "target": "music.track.2",
        "state": clicked_state,
      }),
      "resized": Json::object({
        "state": resized_state,
        "metrics": resized_metrics,
      }),
      "scrolled": Json::object({
        "state": scrolled_state,
        "metrics": scrolled_metrics,
      }),
      "keyed_reuse": keyed,
      "artifacts": Json::object({
        "evidence": "evidence.json",
        "screenshot": "music-dom-after-scroll.png",
        "server_log": "python-http.log",
        "chrome_log": "chrome.log",
      }),
    })
  })
  @fs.remove(profile, recursive=true, allow_missing=true)
  evidence.val
}

///|
/// Build, serve, and validate the music demo through the real DOM backend in
/// headless Chrome. Input is browser input through CDP rather than direct app
/// dispatch; geometry is read back from the live DOM rather than a fake host.
async fn main {
  let command = @argparse.Command(
    "music-web-validate",
    options=[
      @argparse.OptionArg("chrome", long="chrome"),
      @argparse.OptionArg("artifact-dir", long="artifact-dir"),
    ],
    about="Validate the music demo in web DOM with real browser input and geometry",
  )
  let matches = command.parse()
  let root = @env.current_dir().unwrap_or(".")
  require(
    @fs.exists(root + "/core") && @fs.exists(root + "/webdom"),
    "run from the dengui repository root",
  )
  let artifact_arg = one_value(matches, "artifact-dir")
  let artifact_dir = if artifact_arg == "" {
    root + "/_build/music-web-validation"
  } else if artifact_arg.has_prefix("/") {
    artifact_arg
  } else {
    root + "/" + artifact_arg
  }
  @fs.mkdir(artifact_dir, recursive=true, allow_existing=true)
  build_music_dom(root)
  let chrome = choose_chrome(one_value(matches, "chrome"))
  let evidence = validate_music_dom(root, artifact_dir, chrome)
  let evidence_path = artifact_dir + "/evidence.json"
  @fs.write_text(
    evidence_path,
    evidence.stringify(indent=2) + "\n",
    create_mode=@fs.CreateMode::CreateOrTruncate,
  )
  let scrolled = field(field(evidence, "scrolled"), "metrics")
  let state = field(field(evidence, "scrolled"), "state")
  println(
    "music web DOM validation passed: viewport=\{num_field(state, "playlist_viewport_height")} offset=\{num_field(state, "playlist_scroll_offset")} rows=\{num_field(scrolled, "rowCount")} evidence=\{evidence_path}",
  )
}
