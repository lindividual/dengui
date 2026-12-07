///|
pub struct AgentClient {
  priv sock : @socket.Tcp
}

///|
async fn probe_connection(conn : @socket.Tcp) -> Bool {
  let wrote = try conn.write(@utf8.encode("{\"cmd\":\"ping\"}\n")) catch {
    _ => false
  } noraise {
    _ => true
  }
  if !wrote {
    return false
  }
  let response = try
    @async.with_timeout_opt(1500, () => conn.read_until(b"\n"))
  catch {
    _ => None
  } noraise {
    result => result
  }
  match response {
    Some(Some(bytes)) => {
      let parsed = try @json.parse(@utf8.decode_lossy(bytes)) catch {
        _ => Json::null()
      } noraise {
        json => json
      }
      bool_field(parsed, "ok")
    }
    _ => false
  }
}

///|
pub async fn connect_agent(
  port : Int32,
  timeout_ms~ : Int32 = 8000,
  retry_interval_ms~ : Int32 = 100,
) -> AgentClient {
  let deadline = @async.now() + timeout_ms.to_int64()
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
      Some(conn) =>
        if probe_connection(conn) {
          return { sock: conn, }
        } else {
          conn.close()
          @async.sleep(retry_interval_ms)
        }
      None => @async.sleep(retry_interval_ms)
    }
  }
  fail("could not connect to debug port \{port}")
}

///|
async fn AgentClient::send(self : AgentClient, request : Json) -> Json {
  self.sock.write(@utf8.encode(request.stringify() + "\n"))
  guard @async.with_timeout_opt(30000, () => self.sock.read_until(b"\n"))
    is Some(Some(line_bytes)) else {
    fail(
      "debug socket closed or timed out while reading \{string_field(request, "cmd")}",
    )
  }
  let line = @utf8.decode_lossy(line_bytes)
  @json.parse(line) catch {
    err =>
      fail(
        "invalid response to \{string_field(request, "cmd")}: \{line} (\{err})",
      )
  }
}

///|
pub async fn AgentClient::cmd(self : AgentClient, request : Json) -> Json {
  let response = self.send(request)
  if !bool_field(response, "ok") {
    fail("\{string_field(request, "cmd")} failed: \{response.stringify()}")
  }
  response
}

///|
pub async fn AgentClient::cmd_allow_failure(
  self : AgentClient,
  request : Json,
) -> Json {
  self.send(request)
}

///|
pub fn AgentClient::close(self : AgentClient) -> Unit {
  self.sock.close()
}

///|
pub async fn free_port() -> Int32 {
  let server = @socket.TcpServer::TcpServer(@socket.Addr::parse("127.0.0.1:0"))
  let port = server.local_addr().port.to_int()
  server.close()
  port
}
