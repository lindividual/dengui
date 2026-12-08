///|
/// Minimal Chrome DevTools Protocol client used by validation scripts. Keeping
/// this in MoonBit avoids a Python/Playwright dependency just to drive real
/// browser input; Chrome remains the system-under-test dependency.
pub struct CdpClient {
  priv ws : @websocket.Conn
  priv mut next_id : Int
}

///|
fn json_has_object_field(json : Json, key : String) -> Bool {
  match field(json, key) {
    Object(_) => true
    _ => false
  }
}

///|
async fn read_ws_json(ws : @websocket.Conn) -> Json {
  let msg = ws.recv()
  let bytes = msg.read_all()
  @json.parse(@utf8.decode_lossy(bytes)) catch {
    err => fail("invalid CDP websocket JSON: \{err}")
  }
}

///|
/// Create a fresh about:blank target in an already running Chrome/Edge with
/// remote debugging enabled, then connect to its websocket. The caller owns
/// browser startup/shutdown; this client intentionally does not hide that
/// environmental dependency behind a browser download.
pub async fn connect_cdp(debug_port : Int32) -> CdpClient {
  let endpoint = "http://127.0.0.1:\{debug_port}/json/new"
  let (header, body) = @http.put_text(endpoint, "")
  require(
    header.code >= 200 && header.code < 300,
    "CDP target creation failed with HTTP \{header.code}",
  )
  let target = body.json() catch { err => fail("bad CDP target JSON: \{err}") }
  let ws_url = string_field(target, "webSocketDebuggerUrl")
  require(ws_url != "", "CDP target has no websocket URL")
  { ws: @websocket.connect(ws_url), next_id: 0 }
}

///|
pub async fn CdpClient::cmd(
  self : CdpClient,
  method_name : String,
  params : Json,
) -> Json {
  self.next_id = self.next_id + 1
  let id = self.next_id
  self.ws.send_text(
    Json::object({
      "id": id.to_double(),
      "method": method_name,
      "params": params,
    }).stringify(),
  )
  for ;; {
    let response = read_ws_json(self.ws)
    if num_field(response, "id").to_int() == id {
      if json_has_object_field(response, "error") {
        fail("CDP \{method_name} failed: \{response.stringify()}")
      }
      return field(response, "result")
    }
  }
  fail("unreachable CDP response loop")
}

///|
pub async fn CdpClient::navigate(self : CdpClient, url : String) -> Unit {
  ignore(
    self.cmd(
      "Page.navigate",
      Json::object({ "url": url }),
    ),
  )
}

///|
pub async fn CdpClient::evaluate(
  self : CdpClient,
  expression : String,
  await_promise~ : Bool = false,
) -> Json {
  let result = self.cmd(
    "Runtime.evaluate",
    Json::object({
      "expression": expression,
      "returnByValue": true,
      "awaitPromise": await_promise,
    }),
  )
  if json_has_object_field(result, "exceptionDetails") {
    fail("browser evaluation failed: \{result.stringify()}")
  }
  field(field(result, "result"), "value")
}

///|
pub async fn CdpClient::mouse(
  self : CdpClient,
  kind : String,
  x : Double,
  y : Double,
  delta_y~ : Double = 0.0,
) -> Unit {
  let params : Map[String, Json] = {
    "type": kind,
    "x": x,
    "y": y,
    "button": "none",
    "clickCount": 0.0,
  }
  if kind == "mouseWheel" {
    params.set("deltaX", Json::number(0.0))
    params.set("deltaY", Json::number(delta_y))
  }
  ignore(self.cmd("Input.dispatchMouseEvent", Json::object(params)))
}

///|
pub fn CdpClient::close(self : CdpClient) -> Unit {
  self.ws.close()
}
