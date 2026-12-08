///|
using @lib {
  connect_cdp,
  require,
  bool_field,
  num_field,
}

///|
fn one_value(matches : @argparse.Matches, name : String) -> String {
  match matches.values.get(name) {
    Some(values) if values.length() > 0 => values[0]
    _ => ""
  }
}

///|
fn json_text(json : Json) -> String {
  match json {
    String(s) => s
    _ => ""
  }
}

///|
fn json_num_value(json : Json) -> Double {
  match json {
    Number(n, ..) => n
    _ => 0.0
  }
}

///|
fn close_enough(a : Double, b : Double, tolerance : Double) -> Bool {
  let diff = a - b
  let magnitude = if diff < 0.0 { -diff } else { diff }
  magnitude <= tolerance
}

///|
fn probe_state(text : String) -> Json raise {
  @json.parse(text) catch { err => fail("bad virtualprobe state: \{err}") }
}

///|
async fn read_state(client : @lib.CdpClient) -> Json {
  let value = client.evaluate(
    "import('./bundle.js').then(m=>m.deng_state?m.deng_state():'missing deng_state')",
    await_promise=true,
  )
  probe_state(json_text(value))
}

///|
async fn read_metrics(client : @lib.CdpClient) -> Json {
  client.evaluate(
    "(()=>{const h=document.querySelector('[data-testid=\"probe.hover\"]');const l=document.querySelector('[data-testid=\"probe.list\"]');if(!h||!l)return {missing:true};const hr=h.getBoundingClientRect();const lr=l.getBoundingClientRect();const rows=[...document.querySelectorAll('div')].filter(e=>(e.textContent||'').startsWith('probe row')).length;return {missing:false,hx:hr.x+hr.width/2,hy:hr.y+hr.height/2,lx:lr.x+lr.width/2,ly:lr.y+lr.height/2,clientHeight:l.clientHeight,scrollTop:l.scrollTop,rows,status:document.querySelector('[data-testid=\"probe.status\"]').textContent}})()",
  )
}

///|
async fn validate_canvas(client : @lib.CdpClient, url : String) -> Unit {
  client.navigate(url)
  @async.sleep(1200)
  let initial = read_state(client)
  let initial_clip = json_num_value(
    client.evaluate(
      "import('./bundle.js').then(m=>{const f=JSON.parse(m.deng_frame(innerWidth,innerHeight));return Math.max(...f.commands.filter(c=>c.cmd==='clipPush').map(c=>c.h))})",
      await_promise=true,
    ),
  )
  require(
    close_enough(num_field(initial, "viewport_height"), initial_clip, 1.0),
    "canvas viewport fact did not track frame scroll clip: state=\{initial.stringify()} clip=\{initial_clip}",
  )
  client.mouse("mouseMoved", 300.0, 66.0)
  @async.sleep(300)
  let hovered = read_state(client)
  require(
    bool_field(hovered, "hovered"),
    "real browser pointer move did not produce canvas hover enter: \{hovered.stringify()}",
  )
  client.mouse("mouseMoved", 5.0, 5.0)
  @async.sleep(250)
  let unhovered = read_state(client)
  require(
    !bool_field(unhovered, "hovered"),
    "real browser pointer move did not produce canvas hover leave: \{unhovered.stringify()}",
  )
  let size = client.evaluate("({w:innerWidth,h:innerHeight})")
  let x = num_field(size, "w") / 2.0
  let y = num_field(size, "h") * 0.6
  client.mouse("mouseMoved", x, y)
  client.mouse("mouseWheel", x, y, delta_y=480.0)
  @async.sleep(800)
  let scrolled = read_state(client)
  require(
    num_field(scrolled, "scroll_offset") > 0.0,
    "real browser wheel did not produce canvas scroll readback: \{scrolled.stringify()}",
  )
  let scrolled_clip = json_num_value(
    client.evaluate(
      "import('./bundle.js').then(m=>{const f=JSON.parse(m.deng_frame(innerWidth,innerHeight));return Math.max(...f.commands.filter(c=>c.cmd==='clipPush').map(c=>c.h))})",
      await_promise=true,
    ),
  )
  require(
    close_enough(num_field(scrolled, "viewport_height"), scrolled_clip, 1.0),
    "canvas viewport fact diverged from frame scroll clip after input: \{scrolled.stringify()}",
  )
  ignore(
    client.cmd(
      "Emulation.setDeviceMetricsOverride",
      Json::object({
        "width": 320.0,
        "height": 500.0,
        "deviceScaleFactor": 1.0,
        "mobile": false,
      }),
    ),
  )
  @async.sleep(1200)
  let dirty_after_resize = json_num_value(
    client.evaluate(
      "import('./bundle.js').then(m=>m.deng_dirty())",
      await_promise=true,
    ),
  )
  ignore(client.cmd("Emulation.clearDeviceMetricsOverride", Json::object({})))
  require(
    dirty_after_resize == 0.0,
    "canvas viewport feedback did not settle after narrow resize",
  )
  println(
    "web canvas real-input passed: viewport=\{num_field(scrolled, "viewport_height")} offset=\{num_field(scrolled, "scroll_offset")}",
  )
}

///|
/// Drive the browser through Chrome's real input event pipeline. This is
/// deliberately separate from agent-smoke: web apps do not expose the
/// loopback production debug socket, and automation must not synthesize app
/// messages just to make the test green.
async fn main {
  let command = @argparse.Command(
    "web-real-input",
    options=[
      @argparse.OptionArg("url", long="url", default_values=[
        "http://127.0.0.1:18765/index.html",
      ]),
      @argparse.OptionArg("cdp-port", long="cdp-port", default_values=["29229"]),
      @argparse.OptionArg("canvas-url", long="canvas-url", default_values=[
        "http://127.0.0.1:18766/index.html",
      ]),
    ],
    about="Validate web DOM virtualprobe with real browser pointer/wheel input",
  )
  let matches = command.parse()
  let url = one_value(matches, "url")
  let canvas_url = one_value(matches, "canvas-url")
  let cdp_port = @string.parse_int(one_value(matches, "cdp-port"))
  let client = connect_cdp(cdp_port)
  defer client.close()
  ignore(client.cmd("Runtime.enable", Json::object({})))
  ignore(client.cmd("Page.enable", Json::object({})))
  client.navigate(url)
  @async.sleep(1200)

  let initial_metrics = read_metrics(client)
  require(
    !bool_field(initial_metrics, "missing"),
    "virtualprobe DOM nodes missing",
  )
  let initial = read_state(client)
  require(
    num_field(initial, "viewport_height") ==
    num_field(initial_metrics, "clientHeight"),
    "viewport fact did not track DOM clientHeight: state=\{initial.stringify()} metrics=\{initial_metrics.stringify()}",
  )
  require(
    num_field(initial_metrics, "rows") < 60.0,
    "virtual list over-materialized before input: \{initial_metrics.stringify()}",
  )

  client.mouse("mouseMoved", num_field(initial_metrics, "hx"), num_field(initial_metrics, "hy"))
  @async.sleep(350)
  let hovered = read_state(client)
  require(
    bool_field(hovered, "hovered"),
    "real browser pointer move did not produce hover enter: \{hovered.stringify()}",
  )
  client.mouse("mouseMoved", 5.0, 5.0)
  @async.sleep(250)
  let unhovered = read_state(client)
  require(
    !bool_field(unhovered, "hovered"),
    "real browser pointer move did not produce hover leave: \{unhovered.stringify()}",
  )

  client.mouse("mouseMoved", num_field(initial_metrics, "lx"), num_field(initial_metrics, "ly"))
  client.mouse(
    "mouseWheel",
    num_field(initial_metrics, "lx"),
    num_field(initial_metrics, "ly"),
    delta_y=480.0,
  )
  @async.sleep(800)
  let scrolled = read_state(client)
  let scrolled_metrics = read_metrics(client)
  require(
    num_field(scrolled, "scroll_offset") > 0.0,
    "real browser wheel did not produce scroll readback: \{scrolled.stringify()}",
  )
  require(
    num_field(scrolled, "scroll_offset") ==
    num_field(scrolled_metrics, "scrollTop"),
    "scroll readback diverged from DOM scrollTop: state=\{scrolled.stringify()} metrics=\{scrolled_metrics.stringify()}",
  )
  require(
    num_field(scrolled_metrics, "rows") < 60.0,
    "virtual list over-materialized after wheel input: \{scrolled_metrics.stringify()}",
  )
  require(
    num_field(scrolled, "viewport_height") ==
    num_field(scrolled_metrics, "clientHeight"),
    "viewport fact stopped tracking DOM clientHeight after input: \{scrolled.stringify()}",
  )
  println(
    "web DOM real-input passed: viewport=\{num_field(scrolled, "viewport_height")} offset=\{num_field(scrolled, "scroll_offset")} rows=\{num_field(scrolled_metrics, "rows")}",
  )
  validate_canvas(client, canvas_url)
}
