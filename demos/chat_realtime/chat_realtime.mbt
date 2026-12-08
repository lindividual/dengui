///|
/// Madolumo-pattern reference core:
/// - Feature composition via `UpdateResult::map` (auth sub-domain)
/// - SQLite local history (`db.exec` + `db.query`)
/// - Declarative WebSocket & Network subscriptions reconciled from (Model, Environment)
/// - Named ViewModel slices (`session`, `messages`, `composer`) for scoped SwiftUI/Compose updates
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
  messages : Array[ChatMessage]
  draft : String
  online : Bool
  ws_connected : Bool
  hydrated : Bool
  next_seq : Int32
}

///|
pub(all) enum ChatRealtimeEvent {
  Auth(AuthEvent)
  RestoredAddress(String?)
  DbHydrated(Array[ChatMessage])
  EditDraft(String)
  Send
  WsOpened
  WsClosed
  IncomingDm(id~ : String, peer~ : String, body~ : String)
  MessageAcked(String)
  NetworkChanged(Bool)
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
fn load_history_effects() -> Array[@core.Effect[ChatRealtimeEvent]] {
  [
    @core.effect_db_exec(
      "CREATE TABLE IF NOT EXISTS messages (id TEXT PRIMARY KEY, peer TEXT NOT NULL, body TEXT NOT NULL, outgoing INTEGER NOT NULL, status TEXT NOT NULL)",
    ),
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
    ),
  ]
}

///|
pub fn chat_init() -> @core.UpdateResult[ChatRealtimeModel, ChatRealtimeEvent] {
  let model : ChatRealtimeModel = {
    auth: { phase: SignedOut, expired_notice: None, },
    peer: "lin@madolumo.com",
    messages: [],
    draft: "",
    online: true,
    ws_connected: false,
    hydrated: false,
    next_seq: 1,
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
        SignIn(_) => {
          let all = mapped.effects.copy()
          for eff in load_history_effects() {
            all.push(eff)
          }
          @core.with_effects(mapped.model, all)
        }
        _ => mapped
      }
    }
    RestoredAddress(maybe_addr) =>
      match maybe_addr {
        Some(addr) =>
          @core.with_effects(
            { ..model, auth: { phase: SignedIn(addr), expired_notice: None, }, },
            load_history_effects(),
          )
        None => @core.pure({ ..model, hydrated: true, })
      }
    DbHydrated(rows) =>
      @core.pure({
        ..model,
        messages: rows,
        hydrated: true,
        next_seq: model.next_seq + rows.length(),
      })
    EditDraft(text) => @core.pure({ ..model, draft: text, })
    Send => {
      if !(model.auth.phase is SignedIn(_)) {
        return @core.pure(model)
      }
      let body = model.draft.trim().to_owned()
      if body == "" {
        return @core.pure(model)
      }
      let msg_id = "local-" + model.next_seq.to_string()
      let next_msgs = model.messages.copy()
      next_msgs.push({
        id: msg_id,
        peer: model.peer,
        body,
        outgoing: true,
        status: Sending,
      })
      @core.with_effects(
        {
          ..model,
          messages: next_msgs,
          draft: "",
          next_seq: model.next_seq + 1,
        },
        [
          @core.effect_db_exec(
            "INSERT OR REPLACE INTO messages (id, peer, body, outgoing, status) VALUES (?, ?, ?, ?, ?)",
            params=[
              Json::string(msg_id),
              Json::string(model.peer),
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
              "to": Json::string(model.peer),
              "body": Json::string(body),
            }),
          ),
          @core.effect_haptic("light"),
        ],
      )
    }
    WsOpened => @core.pure({ ..model, ws_connected: true, })
    WsClosed => @core.pure({ ..model, ws_connected: false, })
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
    NetworkChanged(online) => @core.pure({ ..model, online, })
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
  if env.lifecycle != "background" {
    subs.push(
      @core.sub_websocket(
        "ws:main",
        "wss://api.madolumo.com/socket/websocket?address=" + addr,
        fn(frame) {
          guard frame is Object(obj) else { return None }
          match obj.get("type") {
            Some(String("open")) => Some(WsOpened)
            Some(String("close")) => Some(WsClosed)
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
  Json::object({
    "signed_in": Json::boolean(signed_in),
    "address": address,
    "expired_notice": notice,
    "online": Json::boolean(model.online),
    "ws_connected": Json::boolean(model.ws_connected),
    "hydrated": Json::boolean(model.hydrated),
    "compact": Json::boolean(env.is_compact()),
  })
}

///|
fn messages_slice(model : ChatRealtimeModel) -> Json {
  Json::object({
    "peer": Json::string(model.peer),
    "items": Json::array(
      model.messages.map(fn(m) {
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
  Json::object({
    "draft": Json::string(model.draft),
    "can_send": Json::boolean(
      model.auth.phase is SignedIn(_) && model.draft.trim() != "",
    ),
  })
}

///|
pub fn chat_view_slices(
  model : ChatRealtimeModel,
  env : @core.Environment,
) -> Map[String, Json] {
  {
    "session": session_slice(model, env),
    "messages": messages_slice(model),
    "composer": composer_slice(model),
  }
}

///|
pub fn chat_view_model(
  model : ChatRealtimeModel,
  env : @core.Environment,
) -> Json {
  Json::object({
    "session": session_slice(model, env),
    "messages": messages_slice(model),
    "composer": composer_slice(model),
  })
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
    "sign_out" => Ok(Auth(SignOut))
    "edit_draft" =>
      match obj.get("text") {
        Some(String(t)) => Ok(EditDraft(t))
        _ => Err("edit_draft requires text")
      }
    "send" => Ok(Send)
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
pub fn register() -> Unit {
  ignore(@bridge.register(spec()))
}

///|
pub extend AuthPhase with Eq::{equal, not_equal}

///|
pub extend MessageStatus with Eq::{equal, not_equal}

///|
pub extend ChatMessage with Eq::{equal, not_equal}
