///|
#derive(Eq, Debug)
pub(all) enum AuthPhase {
  SignedOut
  SignedIn(String)
}

///|
pub(all) struct AuthModel {
  phase : AuthPhase
  expired_notice : String?
}

///|
pub(all) enum AuthEvent {
  SignIn(String)
  SignOut
  SessionExpired(String)
}

///|
fn auth_update(
  ev : AuthEvent,
  _model : AuthModel,
) -> @core.UpdateResult[AuthModel, AuthEvent] {
  match ev {
    SignIn(address) =>
      @core.with_effects({ phase: SignedIn(address), expired_notice: None, }, [
        @core.effect_storage_set("madolumo.auth.address", address),
        @core.effect_haptic("light"),
      ])
    SignOut =>
      @core.with_effect(
        { phase: SignedOut, expired_notice: None, },
        @core.effect_storage_remove("madolumo.auth.address"),
      )
    SessionExpired(reason) =>
      @core.with_effect(
        { phase: SignedOut, expired_notice: Some(reason), },
        @core.effect_storage_remove("madolumo.auth.address"),
      )
  }
}

///|
#derive(Eq, Debug)
pub(all) enum MessageStatus {
  Sending
  Sent
}

///|
#derive(Eq, Debug)
pub(all) struct ChatMessage {
  id : String
  peer : String
  body : String
  outgoing : Bool
  status : MessageStatus
}

///|
pub(all) struct ChatRealtimeModel {
  auth : AuthModel
  peer : String
  peers : Array[String]
  messages : Array[ChatMessage]
  draft : String
  online : Bool
  ws_connected : Bool
  hydrated : Bool
  next_seq : Int32
  realtime : @realtime.RealtimeModel
  is_pro : Bool
  attachment_path : String?
  banner : String?
}

///|
pub(all) enum ChatRealtimeEvent {
  Auth(AuthEvent)
  Realtime(@realtime.RealtimeEvent)
  RestoredAddress(String?)
  DbMigrated(Bool)
  DbHydrated(Array[ChatMessage])
  SelectPeer(String)
  EditDraft(String)
  Send
  WsOpened
  WsClosed
  IncomingDm(id~ : String, peer~ : String, body~ : String)
  MessageAcked(String)
  NetworkChanged(Bool)
  SignInWithApple
  SignInWithGoogle
  PickPhoto
  PhotoPicked(String)
  PhotoUploaded(Bool, String)
  UpgradePro
  ProUpgraded(Bool)
  DismissBanner
}

///|
fn status_name(s : MessageStatus) -> String {
  match s {
    Sending => "sending"
    Sent => "sent"
  }
}

///|
fn parse_status(s : String) -> MessageStatus {
  if s == "sending" {
    Sending
  } else {
    Sent
  }
}

///|
fn chat_realtime_config(addr : String) -> @realtime.RealtimeConfig {
  @realtime.RealtimeConfig::new(
    sub_key="ws:main",
    url="wss://api.madolumo.com/socket/websocket?address=" + addr,
    heartbeat_ms=30000,
    liveness_timeout_ms=10000,
    base_backoff_ms=1000,
    max_backoff_ms=16000,
  )
}

///|
fn migrate_history_effect() -> @core.Effect[ChatRealtimeEvent] {
  @core.effect_db_migrate(
    [
      @core.db_migration(1, [
        @core.db_stmt(
          "CREATE TABLE IF NOT EXISTS messages (id TEXT PRIMARY KEY, peer TEXT NOT NULL, body TEXT NOT NULL, outgoing INTEGER NOT NULL, status TEXT NOT NULL)",
        ),
        @core.db_stmt(
          "CREATE INDEX IF NOT EXISTS idx_messages_peer ON messages(peer)",
        ),
      ]),
    ],
    on_result=Some(fn(res) {
      let ok = match res {
        Object(obj) =>
          match obj.get("ok") {
            Some(True) => true
            _ => false
          }
        _ => true
      }
      Some(DbMigrated(ok))
    }),
  )
}

///|
fn query_history_effect() -> @core.Effect[ChatRealtimeEvent] {
  @core.effect_db_query(
    "SELECT id, peer, body, outgoing, status FROM messages ORDER BY rowid ASC",
    fn(res) {
      let out : Array[ChatMessage] = []
      guard res is Object(obj) else { return Some(DbHydrated(out)) }
      guard obj.get("rows") is Some(Array(rows)) else {
        return Some(DbHydrated(out))
      }
      for row in rows {
        guard row is Object(r) else { continue }
        let id = match r.get("id") {
          Some(String(s)) => s
          _ => continue
        }
        let peer = match r.get("peer") {
          Some(String(s)) => s
          _ => "general"
        }
        let body = match r.get("body") {
          Some(String(s)) => s
          _ => ""
        }
        let outgoing = match r.get("outgoing") {
          Some(Number(n, ..)) => n != 0.0
          Some(True) => true
          _ => false
        }
        let status = match r.get("status") {
          Some(String(s)) => parse_status(s)
          _ => Sent
        }
        out.push({ id, peer, body, outgoing, status, })
      }
      Some(DbHydrated(out))
    },
  )
}

///|
pub fn chat_init() -> @core.UpdateResult[ChatRealtimeModel, ChatRealtimeEvent] {
  let model : ChatRealtimeModel = {
    auth: { phase: SignedOut, expired_notice: None, },
    peer: "lin@madolumo.com",
    peers: ["lin@madolumo.com", "kai@madolumo.com", "team@madolumo.com"],
    messages: [],
    draft: "",
    online: true,
    ws_connected: false,
    hydrated: false,
    next_seq: 1,
    realtime: @realtime.realtime_init(chat_realtime_config("")),
    is_pro: false,
    attachment_path: None,
    banner: None,
  }
  @core.with_effect(
    model,
    @core.effect_storage_get("madolumo.auth.address", fn(res) {
      match res {
        Object(obj) =>
          match obj.get("value") {
            Some(String(addr)) if addr != "" =>
              Some(RestoredAddress(Some(addr)))
            _ => Some(RestoredAddress(None))
          }
        String(addr) if addr != "" => Some(RestoredAddress(Some(addr)))
        _ => Some(RestoredAddress(None))
      }
    }),
  )
}

///|
fn sync_realtime_flags(
  parent : ChatRealtimeModel,
  rt : @realtime.RealtimeModel,
) -> ChatRealtimeModel {
  {
    ..parent,
    realtime: rt,
    online: rt.network_online,
    ws_connected: rt.status == @realtime.RealtimeStatus::Connected,
  }
}

///|
fn scope_rt(
  parent : ChatRealtimeModel,
  ev : @realtime.RealtimeEvent,
) -> @core.UpdateResult[ChatRealtimeModel, ChatRealtimeEvent] {
  @core.scope_update(
    parent,
    fn(p) { p.realtime },
    sync_realtime_flags,
    @realtime.realtime_update,
    ev,
    fn(re) { Realtime(re) },
    key_prefix="rt",
  )
}

///|
fn insert_message_with_effects(
  model : ChatRealtimeModel,
  peer : String,
  body : String,
  clear_draft : Bool,
) -> @core.UpdateResult[ChatRealtimeModel, ChatRealtimeEvent] {
  let msg_id = "local-" + model.next_seq.to_string()
  let next_msgs = model.messages.copy()
  next_msgs.push({ id: msg_id, peer, body, outgoing: true, status: Sending, })
  @core.with_effects(
    {
      ..model,
      messages: next_msgs,
      draft: if clear_draft {
        ""
      } else {
        model.draft
      },
      next_seq: model.next_seq + 1,
    },
    [
      @core.effect_db_exec(
        "INSERT OR REPLACE INTO messages (id, peer, body, outgoing, status) VALUES (?, ?, ?, ?, ?)",
        params=[
          Json::string(msg_id),
          Json::string(peer),
          Json::string(body),
          Json::number(1.0),
          Json::string("sending"),
        ],
      ),
      @core.effect_ws_send(
        "ws:main",
        Json::object({
          "event": Json::string("dm"),
          "id": Json::string(msg_id),
          "to": Json::string(peer),
          "body": Json::string(body),
        }),
      ),
      @core.effect_haptic("light"),
    ],
  )
}

///|
fn banner_effect() -> @core.Effect[ChatRealtimeEvent] {
  @core.effect_debounce("chat.banner", 2500, fn() { Some(DismissBanner) })
}

///|
pub fn chat_update(
  event : ChatRealtimeEvent,
  model : ChatRealtimeModel,
) -> @core.UpdateResult[ChatRealtimeModel, ChatRealtimeEvent] {
  match event {
    Auth(auth_ev) => {
      let mapped = auth_update(auth_ev, model.auth).map(
        fn(next_auth) {
          let reset_ws = next_auth.phase is SignedOut
          {
            ..model,
            auth: next_auth,
            ws_connected: if reset_ws {
              false
            } else {
              model.ws_connected
            },
          }
        },
        fn(ae) { Auth(ae) },
      )
      match auth_ev {
        SignIn(addr) => {
          let updated_rt_cfg = chat_realtime_config(addr)
          let base = {
            ..mapped.model,
            realtime: { ..mapped.model.realtime, config: updated_rt_cfg, },
          }
          let rt_step = scope_rt(base, @realtime.RealtimeEvent::Connect)
          @core.with_effects(rt_step.model, mapped.effects)
          .and_effects(rt_step.effects)
          .and_effect(migrate_history_effect())
        }
        SignOut | SessionExpired(_) => {
          let rt_step = scope_rt(
            mapped.model,
            @realtime.RealtimeEvent::Disconnect,
          )
          @core.with_effects(rt_step.model, mapped.effects)
          .and_effects(rt_step.effects)
          .and_effect(@core.effect_cancel_key("chat.banner"))
        }
      }
    }
    Realtime(rt_ev) => scope_rt(model, rt_ev)
    RestoredAddress(maybe_addr) =>
      match maybe_addr {
        Some(addr) => {
          let signed = {
            ..model,
            auth: { phase: SignedIn(addr), expired_notice: None, },
            realtime: { ..model.realtime, config: chat_realtime_config(addr), },
          }
          scope_rt(signed, @realtime.RealtimeEvent::Connect).and_effect(
            migrate_history_effect(),
          )
        }
        None => @core.pure({ ..model, hydrated: true, })
      }
    DbMigrated(ok) =>
      if !(model.auth.phase is SignedIn(_)) {
        @core.pure(model)
      } else if ok {
        @core.with_effect(model, query_history_effect())
      } else {
        @core.pure({ ..model, hydrated: true, })
      }
    DbHydrated(rows) =>
      @core.pure({
        ..model,
        messages: rows,
        hydrated: true,
        next_seq: model.next_seq + rows.length(),
      })
    SelectPeer(next_peer) => {
      let trimmed = next_peer.trim().to_owned()
      if trimmed == "" || trimmed == model.peer {
        return @core.pure(model)
      }
      let peers = model.peers.copy()
      if !peers.contains(trimmed) {
        peers.push(trimmed)
      }
      @core.pure({ ..model, peer: trimmed, peers, })
    }
    EditDraft(text) => @core.pure({ ..model, draft: text, })
    Send => {
      if !(model.auth.phase is SignedIn(_)) {
        return @core.pure(model)
      }
      let body = model.draft.trim().to_owned()
      if body == "" {
        return @core.pure(model)
      }
      insert_message_with_effects(model, model.peer, body, true)
    }
    WsOpened => scope_rt(model, @realtime.RealtimeEvent::WsOpened)
    WsClosed => scope_rt(model, @realtime.RealtimeEvent::WsClosed(None))
    IncomingDm(id~, peer~, body~) => {
      for existing in model.messages {
        if existing.id == id {
          return @core.pure(model)
        }
      }
      let next_msgs = model.messages.copy()
      next_msgs.push({ id, peer, body, outgoing: false, status: Sent, })
      @core.with_effect(
        { ..model, messages: next_msgs, },
        @core.effect_db_exec(
          "INSERT OR REPLACE INTO messages (id, peer, body, outgoing, status) VALUES (?, ?, ?, ?, ?)",
          params=[
            Json::string(id),
            Json::string(peer),
            Json::string(body),
            Json::number(0.0),
            Json::string("sent"),
          ],
        ),
      )
    }
    MessageAcked(msg_id) => {
      let next_msgs = model.messages.map(fn(m) {
        if m.id == msg_id {
          { ..m, status: Sent, }
        } else {
          m
        }
      })
      @core.with_effect(
        { ..model, messages: next_msgs, },
        @core.effect_db_exec("UPDATE messages SET status = ? WHERE id = ?", params=[
          Json::string("sent"),
          Json::string(msg_id),
        ]),
      )
    }
    NetworkChanged(online) =>
      scope_rt(model, @realtime.RealtimeEvent::NetworkChanged(online))
    SignInWithApple =>
      @core.with_effect(
        model,
        @core.effect(
          "auth.apple_signin",
          Json::object(Map([])),
          on_result=Some(fn(res) {
            guard res is Object(obj) else { return None }
            match (obj.get("ok"), obj.get("email")) {
              (Some(True), Some(String(email))) if email != "" =>
                Some(Auth(SignIn(email)))
              _ => None
            }
          }),
        ),
      )
    SignInWithGoogle =>
      @core.with_effect(
        model,
        @core.effect(
          "auth.google_signin",
          Json::object(Map([])),
          on_result=Some(fn(res) {
            guard res is Object(obj) else { return None }
            match (obj.get("ok"), obj.get("email")) {
              (Some(True), Some(String(email))) if email != "" =>
                Some(Auth(SignIn(email)))
              _ => None
            }
          }),
        ),
      )
    PickPhoto =>
      if !(model.auth.phase is SignedIn(_)) {
        @core.pure(model)
      } else {
        @core.with_effect(
          model,
          @core.effect(
            "photos.pick",
            Json::object(Map([])),
            on_result=Some(fn(res) {
              guard res is Object(obj) else { return None }
              match (obj.get("ok"), obj.get("path")) {
                (Some(True), Some(String(path))) if path != "" =>
                  Some(PhotoPicked(path))
                _ => None
              }
            }),
          ),
        )
      }
    PhotoPicked(path) =>
      @core.with_effect(
        {
          ..model,
          attachment_path: Some(path),
          banner: Some("Uploading photo..."),
        },
        @core.effect_http_upload("https://api.madolumo.com/v1/media", path, fn(
          res,
        ) {
          guard res is Object(obj) else {
            return Some(PhotoUploaded(false, "upload failed"))
          }
          if obj.get("ok") is Some(True) {
            let url = match obj.get("url") {
              Some(String(u)) => u
              _ => path
            }
            Some(PhotoUploaded(true, url))
          } else {
            let err = match obj.get("error") {
              Some(String(e)) => e
              _ => "upload rejected"
            }
            Some(PhotoUploaded(false, err))
          }
        }),
      )
    PhotoUploaded(ok, info) =>
      if ok {
        let base = {
          ..model,
          attachment_path: None,
          banner: Some("Photo sent"),
        }
        insert_message_with_effects(base, model.peer, "[photo] " + info, false).and_effect(
          banner_effect(),
        )
      } else {
        @core.with_effect(
          {
            ..model,
            attachment_path: None,
            banner: Some("Upload error: " + info),
          },
          banner_effect(),
        )
      }
    UpgradePro =>
      @core.with_effect(
        model,
        @core.effect(
          "iap.purchase",
          Json::object({ "product_id": Json::string("madolumo.pro.monthly") }),
          on_result=Some(fn(res) {
            guard res is Object(obj) else { return Some(ProUpgraded(false)) }
            Some(ProUpgraded(obj.get("ok") is Some(True)))
          }),
        ),
      )
    ProUpgraded(ok) =>
      @core.with_effect(
        {
          ..model,
          is_pro: model.is_pro || ok,
          banner: Some(
            if ok {
              "Madolumo Pro unlocked"
            } else {
              "Purchase cancelled"
            },
          ),
        },
        banner_effect(),
      )
    DismissBanner => @core.pure({ ..model, banner: None, })
  }
}

///|
pub fn chat_subscriptions(
  model : ChatRealtimeModel,
  env : @core.Environment,
) -> Array[@core.Sub[ChatRealtimeEvent]] {
  guard model.auth.phase is SignedIn(addr) else { return [] }
  let subs : Array[@core.Sub[ChatRealtimeEvent]] = [
    @core.sub_network("net:path", fn(payload) {
      match payload {
        Object(obj) =>
          match obj.get("online") {
            Some(True) => Some(NetworkChanged(true))
            Some(False) => Some(NetworkChanged(false))
            _ => None
          }
        _ => None
      }
    }),
  ]
  let can_socket = model.realtime.network_online &&
    !model.realtime.in_background &&
    env.lifecycle != "background"
  let want_socket = match model.realtime.status {
    @realtime.RealtimeStatus::Connecting
    | @realtime.RealtimeStatus::Connected => true
    @realtime.RealtimeStatus::Disconnected
    | @realtime.RealtimeStatus::Reconnecting(..) => false
  }
  if can_socket && want_socket {
    subs.push(
      @core.sub_websocket(
        "ws:main",
        "wss://api.madolumo.com/socket/websocket?address=" + addr,
        fn(frame) {
          guard frame is Object(obj) else { return None }
          match obj.get("type") {
            Some(String("open")) => Some(WsOpened)
            Some(String("close")) => Some(WsClosed)
            Some(String("error")) => {
              let msg = match obj.get("error") {
                Some(String(s)) => s
                _ => "websocket error"
              }
              Some(Realtime(@realtime.RealtimeEvent::WsError(msg)))
            }
            Some(String("pong")) | Some(String("heartbeat_ack")) =>
              Some(Realtime(@realtime.RealtimeEvent::PongReceived))
            Some(String("dm")) => {
              let id = match obj.get("id") {
                Some(String(s)) => s
                _ => return None
              }
              let peer = match obj.get("peer") {
                Some(String(s)) => s
                _ => "unknown"
              }
              let body = match obj.get("body") {
                Some(String(s)) => s
                _ => ""
              }
              Some(IncomingDm(id~, peer~, body~))
            }
            Some(String("ack")) =>
              match obj.get("id") {
                Some(String(id)) => Some(MessageAcked(id))
                _ => None
              }
            Some(String("auth_expired")) =>
              Some(
                Auth(SessionExpired("Session expired, please sign in again")),
              )
            _ => None
          }
        },
      ),
    )
  }
  if can_socket && model.ws_connected {
    subs.push(
      @core.sub_interval("ws:main:hb", model.realtime.config.heartbeat_ms, fn(
        _,
      ) {
        Some(Realtime(@realtime.RealtimeEvent::HeartbeatTick))
      }),
    )
  }
  subs
}

///|
fn session_slice(model : ChatRealtimeModel, env : @core.Environment) -> Json {
  let (signed_in, address) = match model.auth.phase {
    SignedIn(addr) => (true, Json::string(addr))
    SignedOut => (false, Json::null())
  }
  let notice = match model.auth.expired_notice {
    Some(msg) => Json::string(msg)
    None => Json::null()
  }
  let banner = match model.banner {
    Some(b) => Json::string(b)
    None => Json::null()
  }
  Json::object({
    "signed_in": Json::boolean(signed_in),
    "address": address,
    "expired_notice": notice,
    "online": Json::boolean(model.online),
    "ws_connected": Json::boolean(model.ws_connected),
    "connection_status": Json::string(
      @realtime.realtime_status_name(model.realtime.status),
    ),
    "hydrated": Json::boolean(model.hydrated),
    "compact": Json::boolean(env.is_compact()),
    "is_pro": Json::boolean(model.is_pro),
    "banner": banner,
  })
}

///|
priv struct MessageInput {
  peer : String
  peers : Array[String]
  messages : Array[ChatMessage]
}

///|
impl Eq for MessageInput with fn equal(a, b) {
  a.peer == b.peer &&
  physical_equal(a.peers, b.peers) &&
  physical_equal(a.messages, b.messages)
}

///|
fn message_input(model : ChatRealtimeModel) -> MessageInput {
  { peer: model.peer, peers: model.peers, messages: model.messages, }
}

///|
fn messages_slice(model : MessageInput) -> Json {
  Json::object({
    "peer": Json::string(model.peer),
    "peers": Json::array(model.peers.map(Json::string)),
    "items": Json::array(
      model.messages
      .filter(fn(m) { m.peer == model.peer })
      .map(fn(m) {
        Json::object({
          "id": Json::string(m.id),
          "peer": Json::string(m.peer),
          "body": Json::string(m.body),
          "outgoing": Json::boolean(m.outgoing),
          "status": Json::string(status_name(m.status)),
        })
      }),
    ),
  })
}

///|
fn composer_slice(model : ChatRealtimeModel) -> Json {
  let attachment = match model.attachment_path {
    Some(p) => Json::string(p)
    None => Json::null()
  }
  Json::object({
    "draft": Json::string(model.draft),
    "can_send": Json::boolean(
      model.auth.phase is SignedIn(_) && model.draft.trim() != "",
    ),
    "attachment_path": attachment,
  })
}

///|
pub fn chat_view_slices(
  model : ChatRealtimeModel,
  env : @core.Environment,
) -> Map[String, Json] {
  {
    "session": session_slice(model, env),
    "messages": messages_slice(message_input(model)),
    "composer": composer_slice(model),
  }
}

///|
pub fn chat_view_model(
  model : ChatRealtimeModel,
  env : @core.Environment,
) -> Json {
  Json::object(chat_view_slices(model, env))
}

///|
pub fn chat_decode_event(json : Json) -> Result[ChatRealtimeEvent, String] {
  guard json is Object(obj) else { return Err("event must be a JSON object") }
  let kind = match obj.get("type") {
    Some(String(s)) => s
    _ => return Err("missing event type")
  }
  match kind {
    "sign_in" =>
      match obj.get("address") {
        Some(String(addr)) if addr != "" => Ok(Auth(SignIn(addr)))
        _ => Err("sign_in requires address")
      }
    "sign_in_apple" => Ok(SignInWithApple)
    "sign_in_google" => Ok(SignInWithGoogle)
    "sign_out" => Ok(Auth(SignOut))
    "select_peer" =>
      match obj.get("peer") {
        Some(String(p)) if p != "" => Ok(SelectPeer(p))
        _ => Err("select_peer requires peer")
      }
    "edit_draft" =>
      match obj.get("text") {
        Some(String(t)) => Ok(EditDraft(t))
        _ => Err("edit_draft requires text")
      }
    "send" => Ok(Send)
    "pick_photo" => Ok(PickPhoto)
    "upgrade_pro" => Ok(UpgradePro)
    other => Err("unknown chat event: " + other)
  }
}

///|
pub fn spec() -> @core.AppSpec[ChatRealtimeModel, ChatRealtimeEvent] {
  @core.AppSpec::new(
    init=chat_init,
    update=chat_update,
    view_model=chat_view_model,
    decode_event=chat_decode_event,
    subscriptions=chat_subscriptions,
    view_slices=chat_view_slices,
  )
}

///|
pub fn runtime() -> @core.Core[ChatRealtimeModel, ChatRealtimeEvent] {
  let base = spec()
  @core.Core::with_slices(
    {
      ..base,
      view_slices: fn(m, env) {
        { "session": session_slice(m, env), "composer": composer_slice(m) }
      },
    },
    {
      "messages": @core.Slice::select(
        fn(m, _) { message_input(m) },
        messages_slice,
      ),
    },
    mirror=true,
  )
}

///|
pub fn register() -> Unit {
  @bridge.register_core(runtime())
}

///|
pub extend AuthPhase with Eq::{equal, not_equal}

///|
pub extend MessageStatus with Eq::{equal, not_equal}

///|
pub extend ChatMessage with Eq::{equal, not_equal}
