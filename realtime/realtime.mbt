///|
/// Reusable pure MoonBit realtime connection state machine:
/// - Declarative WebSocket, interval heartbeat, and network subscriptions
/// - Keyed liveness timeout and bounded exponential reconnect backoff
/// - Background/offline pause with immediate foreground/online recovery
pub(all) struct RealtimeConfig {
  sub_key : String
  url : String
  headers : Map[String, String]
  heartbeat_ms : Int32
  liveness_timeout_ms : Int32
  base_backoff_ms : Int32
  max_backoff_ms : Int32
  heartbeat_payload : Json
}

///|
fn safe_liveness_timeout_ms(cfg : RealtimeConfig) -> Int32 {
  if cfg.liveness_timeout_ms <= 0 {
    1000
  } else {
    cfg.liveness_timeout_ms
  }
}

///|
fn safe_heartbeat_ms(cfg : RealtimeConfig) -> Int32 {
  let lt = safe_liveness_timeout_ms(cfg)
  let raw = if cfg.heartbeat_ms <= 0 { 30000 } else { cfg.heartbeat_ms }
  if raw <= lt {
    if lt > 2147483647 - 1000 {
      2147483647
    } else {
      lt + 1000
    }
  } else {
    raw
  }
}

///|
pub fn RealtimeConfig::new(
  sub_key~ : String,
  url~ : String,
  headers~ : Map[String, String] = Map([]),
  heartbeat_ms~ : Int32 = 30000,
  liveness_timeout_ms~ : Int32 = 10000,
  base_backoff_ms~ : Int32 = 1000,
  max_backoff_ms~ : Int32 = 30000,
  heartbeat_payload~ : Json = Json::object({ "type": Json::string("heartbeat") }),
) -> RealtimeConfig {
  let raw_cfg : RealtimeConfig = {
    sub_key,
    url,
    headers,
    heartbeat_ms,
    liveness_timeout_ms,
    base_backoff_ms,
    max_backoff_ms,
    heartbeat_payload,
  }
  {
    ..raw_cfg,
    heartbeat_ms: safe_heartbeat_ms(raw_cfg),
    liveness_timeout_ms: safe_liveness_timeout_ms(raw_cfg),
  }
}

///|
#derive(Eq, Debug)
pub(all) enum RealtimeStatus {
  Disconnected
  Connecting
  Connected
  Reconnecting(attempt~ : Int32, backoff_ms~ : Int32)
}

///|
pub(all) struct RealtimeModel {
  config : RealtimeConfig
  enabled : Bool
  status : RealtimeStatus
  attempt : Int32
  awaiting_pong : Bool
  heartbeat_seq : Int32
  network_online : Bool
  in_background : Bool
  last_error : String?
  connected_count : Int32
  reconnect_count : Int32
}

///|
#derive(Eq, Debug)
pub(all) enum RealtimeEvent {
  Connect
  Disconnect
  WsOpened
  WsClosed(String?)
  WsError(String)
  HeartbeatTick
  PongReceived
  PongReceivedSeq(Int32)
  LivenessTimeout
  LivenessTimeoutSeq(Int32)
  ReconnectTimerFired
  NetworkChanged(Bool)
  LifecycleChanged(String)
}

///|
/// Compute deterministic capped exponential backoff in milliseconds.
/// Overflow-safe for arbitrary `Int32` inputs; result is always within `[safe_base, safe_max]`.
pub fn compute_backoff_ms(
  attempt : Int32,
  base_ms : Int32,
  max_ms : Int32,
) -> Int32 {
  let safe_base = if base_ms <= 0 {
    100
  } else if base_ms > 600000 {
    600000
  } else {
    base_ms
  }
  let safe_max = if max_ms < safe_base {
    safe_base
  } else if max_ms > 3600000 {
    3600000
  } else {
    max_ms
  }
  let exp = if attempt <= 0 { 0 } else if attempt > 16 { 16 } else { attempt }
  let mut delay = safe_base
  let mut i = 0
  while i < exp && delay < safe_max {
    if delay > safe_max / 2 {
      delay = safe_max
    } else {
      delay = delay * 2
    }
    i = i + 1
  }
  // Deterministic decorrelated jitter up to +15% of base, clamped to safe_max
  let jitter_span = safe_base / 6
  let jitter = if jitter_span > 0 { exp * 37 % jitter_span } else { 0 }
  let with_jitter = if delay > safe_max - jitter {
    safe_max
  } else {
    delay + jitter
  }
  if with_jitter < safe_base {
    safe_base
  } else {
    with_jitter
  }
}

///|
pub fn realtime_init(config : RealtimeConfig) -> RealtimeModel {
  {
    config,
    enabled: false,
    status: Disconnected,
    attempt: 0,
    awaiting_pong: false,
    heartbeat_seq: 0,
    network_online: true,
    in_background: false,
    last_error: None,
    connected_count: 0,
    reconnect_count: 0,
  }
}

///|
fn reconnect_key(m : RealtimeModel) -> String {
  m.config.sub_key + ":reconnect"
}

///|
fn liveness_key(m : RealtimeModel) -> String {
  m.config.sub_key + ":liveness"
}

///|
fn heartbeat_payload_with_seq(base : Json, seq : Int32) -> Json {
  match base {
    Object(obj) => {
      let next : Map[String, Json] = Map([])
      for k, v in obj {
        next[k] = v
      }
      if !next.contains("seq") {
        next["seq"] = Json::number(seq.to_double())
      }
      Json::object(next)
    }
    _ => base
  }
}

///|
fn schedule_reconnect(
  m : RealtimeModel,
  err : String?,
) -> @core.UpdateResult[RealtimeModel, RealtimeEvent] {
  if !m.enabled || !m.network_online || m.in_background {
    return @core.with_effects(
      {
        ..m,
        status: Disconnected,
        awaiting_pong: false,
        heartbeat_seq: m.heartbeat_seq + 1,
        last_error: err,
      },
      [
        @core.effect_cancel_key(liveness_key(m)),
        @core.effect_cancel_key(reconnect_key(m)),
      ],
    )
  }
  let next_attempt = m.attempt + 1
  let backoff = compute_backoff_ms(
    m.attempt,
    m.config.base_backoff_ms,
    m.config.max_backoff_ms,
  )
  @core.with_effects(
    {
      ..m,
      status: Reconnecting(attempt=next_attempt, backoff_ms=backoff),
      attempt: next_attempt,
      awaiting_pong: false,
      heartbeat_seq: m.heartbeat_seq + 1,
      last_error: err,
      reconnect_count: m.reconnect_count + 1,
    },
    [
      @core.effect_cancel_key(liveness_key(m)),
      @core.effect_debounce(reconnect_key(m), backoff, fn() {
        Some(ReconnectTimerFired)
      }),
    ],
  )
}

///|
fn begin_connecting(
  m : RealtimeModel,
) -> @core.UpdateResult[RealtimeModel, RealtimeEvent] {
  @core.with_effects(
    {
      ..m,
      status: Connecting,
      awaiting_pong: false,
      heartbeat_seq: m.heartbeat_seq + 1,
    },
    [
      @core.effect_cancel_key(liveness_key(m)),
      @core.effect_cancel_key(reconnect_key(m)),
    ],
  )
}

///|
pub fn realtime_update(
  ev : RealtimeEvent,
  m : RealtimeModel,
) -> @core.UpdateResult[RealtimeModel, RealtimeEvent] {
  match ev {
    Connect => {
      let enabled_model = { ..m, enabled: true, attempt: 0, last_error: None, }
      if !enabled_model.network_online || enabled_model.in_background {
        return @core.pure({
          ..enabled_model,
          status: Disconnected,
          awaiting_pong: false,
        })
      }
      if enabled_model.status == Connected || enabled_model.status == Connecting {
        return @core.pure(enabled_model)
      }
      begin_connecting(enabled_model)
    }
    Disconnect =>
      @core.with_effects(
        {
          ..m,
          enabled: false,
          status: Disconnected,
          attempt: 0,
          awaiting_pong: false,
          heartbeat_seq: m.heartbeat_seq + 1,
          last_error: None,
        },
        [
          @core.effect_cancel_key(liveness_key(m)),
          @core.effect_cancel_key(reconnect_key(m)),
        ],
      )
    WsOpened =>
      if !m.enabled {
        @core.pure({
          ..m,
          status: Disconnected,
          awaiting_pong: false,
          heartbeat_seq: m.heartbeat_seq + 1,
        })
      } else {
        @core.with_effects(
          {
            ..m,
            status: Connected,
            attempt: 0,
            awaiting_pong: false,
            heartbeat_seq: m.heartbeat_seq + 1,
            last_error: None,
            connected_count: m.connected_count + 1,
          },
          [
            @core.effect_cancel_key(liveness_key(m)),
            @core.effect_cancel_key(reconnect_key(m)),
          ],
        )
      }
    WsClosed(reason) =>
      if m.status == Disconnected {
        @core.pure(m)
      } else {
        schedule_reconnect(m, reason)
      }
    WsError(err) =>
      if !m.enabled {
        @core.pure({
          ..m,
          status: Disconnected,
          awaiting_pong: false,
          last_error: Some(err),
        })
      } else {
        schedule_reconnect(m, Some(err))
      }
    HeartbeatTick =>
      if m.status != Connected || !m.enabled {
        @core.pure({ ..m, awaiting_pong: false, })
      } else if m.awaiting_pong {
        @core.pure(m)
      } else {
        let seq = m.heartbeat_seq + 1
        let timeout_ms = safe_liveness_timeout_ms(m.config)
        @core.with_effects(
          { ..m, awaiting_pong: true, heartbeat_seq: seq, },
          [
            @core.effect_ws_send(
              m.config.sub_key,
              heartbeat_payload_with_seq(m.config.heartbeat_payload, seq),
            ),
            @core.effect_debounce(liveness_key(m), timeout_ms, fn() {
              Some(LivenessTimeoutSeq(seq))
            }),
          ],
        )
      }
    PongReceived =>
      if m.awaiting_pong {
        @core.with_effect(
          { ..m, awaiting_pong: false, last_error: None, },
          @core.effect_cancel_key(liveness_key(m)),
        )
      } else {
        @core.pure(m)
      }
    PongReceivedSeq(seq) =>
      if m.awaiting_pong && seq == m.heartbeat_seq {
        @core.with_effect(
          { ..m, awaiting_pong: false, last_error: None, },
          @core.effect_cancel_key(liveness_key(m)),
        )
      } else {
        @core.pure(m)
      }
    LivenessTimeout =>
      if m.status == Connected && m.awaiting_pong {
        schedule_reconnect(m, Some("liveness timeout"))
      } else {
        @core.pure(m)
      }
    LivenessTimeoutSeq(seq) =>
      if m.status == Connected && m.awaiting_pong && seq == m.heartbeat_seq {
        schedule_reconnect(m, Some("liveness timeout"))
      } else {
        @core.pure(m)
      }
    ReconnectTimerFired =>
      if m.enabled && m.network_online && !m.in_background {
        match m.status {
          Reconnecting(..) | Disconnected => begin_connecting(m)
          Connecting | Connected => @core.pure(m)
        }
      } else {
        @core.pure(m)
      }
    NetworkChanged(online) => {
      if online == m.network_online {
        return @core.pure(m)
      }
      let next = { ..m, network_online: online, }
      if !online {
        @core.with_effects(
          {
            ..next,
            status: Disconnected,
            awaiting_pong: false,
            heartbeat_seq: next.heartbeat_seq + 1,
          },
          [
            @core.effect_cancel_key(liveness_key(next)),
            @core.effect_cancel_key(reconnect_key(next)),
          ],
        )
      } else if next.enabled && !next.in_background {
        begin_connecting({ ..next, attempt: 0, })
      } else {
        @core.pure(next)
      }
    }
    LifecycleChanged(lifecycle) => {
      let bg = lifecycle == "background"
      if bg == m.in_background {
        return @core.pure(m)
      }
      let next = { ..m, in_background: bg, }
      if bg {
        @core.with_effects(
          {
            ..next,
            status: Disconnected,
            awaiting_pong: false,
            heartbeat_seq: next.heartbeat_seq + 1,
          },
          [
            @core.effect_cancel_key(liveness_key(next)),
            @core.effect_cancel_key(reconnect_key(next)),
          ],
        )
      } else if next.enabled && next.network_online {
        begin_connecting({ ..next, attempt: 0, })
      } else {
        @core.pure(next)
      }
    }
  }
}

///|
/// Declarative subscriptions required by the current `RealtimeModel` + `Environment`.
pub fn realtime_subscriptions(
  m : RealtimeModel,
  env : @core.Environment,
) -> Array[@core.Sub[RealtimeEvent]] {
  if !m.enabled {
    return []
  }
  let subs : Array[@core.Sub[RealtimeEvent]] = [
    @core.sub_network(m.config.sub_key + ":net", fn(payload) {
      guard payload is Object(obj) else { return None }
      match obj.get("online") {
        Some(True) => Some(NetworkChanged(true))
        Some(False) => Some(NetworkChanged(false))
        _ => None
      }
    }),
  ]
  let can_socket = m.network_online &&
    !m.in_background &&
    env.lifecycle != "background"
  let want_socket = match m.status {
    Connecting | Connected => true
    Disconnected | Reconnecting(..) => false
  }
  if can_socket && want_socket {
    subs.push(
      @core.sub_websocket(
        m.config.sub_key,
        m.config.url,
        headers=m.config.headers,
        fn(payload) {
          guard payload is Object(obj) else { return None }
          match obj.get("type") {
            Some(String("open")) => Some(WsOpened)
            Some(String("close")) => Some(WsClosed(None))
            Some(String("error")) => {
              let msg = match obj.get("error") {
                Some(String(s)) => s
                _ => "websocket error"
              }
              Some(WsError(msg))
            }
            Some(String("pong")) | Some(String("heartbeat_ack")) => {
              let seq_val = match obj.get("seq") {
                Some(Number(n, ..)) => Some(n.to_int())
                _ =>
                  match obj.get("nonce") {
                    Some(Number(n, ..)) => Some(n.to_int())
                    _ => None
                  }
              }
              match seq_val {
                Some(seq) => Some(PongReceivedSeq(seq))
                None => Some(PongReceived)
              }
            }
            _ => None
          }
        },
      ),
    )
  }
  if can_socket && m.status == Connected {
    let hb_ms = safe_heartbeat_ms(m.config)
    subs.push(
      @core.sub_interval(m.config.sub_key + ":hb", hb_ms, fn(_) {
        Some(HeartbeatTick)
      }),
    )
  }
  subs
}

///|
pub fn realtime_status_name(status : RealtimeStatus) -> String {
  match status {
    Disconnected => "disconnected"
    Connecting => "connecting"
    Connected => "connected"
    Reconnecting(..) => "reconnecting"
  }
}

///|
pub fn realtime_view_json(m : RealtimeModel) -> Json {
  let obj : Map[String, Json] = {
    "enabled": Json::boolean(m.enabled),
    "status": Json::string(realtime_status_name(m.status)),
    "attempt": Json::number(m.attempt.to_double()),
    "awaiting_pong": Json::boolean(m.awaiting_pong),
    "online": Json::boolean(m.network_online),
    "in_background": Json::boolean(m.in_background),
    "connected_count": Json::number(m.connected_count.to_double()),
    "reconnect_count": Json::number(m.reconnect_count.to_double()),
  }
  match m.status {
    Reconnecting(attempt~, backoff_ms~) => {
      obj["reconnect_attempt"] = Json::number(attempt.to_double())
      obj["backoff_ms"] = Json::number(backoff_ms.to_double())
    }
    _ => ()
  }
  match m.last_error {
    Some(err) => obj["last_error"] = Json::string(err)
    None => ()
  }
  Json::object(obj)
}
