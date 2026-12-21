///|
#derive(Eq, FromJson, ToJson)
pub struct Saved {
  account : String
  document : String
  previous : String
  revision : Int32
}

///|
#derive(Eq)
pub struct Model {
  saved : Saved
  draft : String
  input : String
  editor : Bool
  connected : Bool
  waiting : Bool
  hidden : Bool
  credited : Bool
  notice : String
}

///|
#derive(FromJson, ToJson)
pub(all) enum Event {
  Choose(String)
  Replay
  Live
  Connect
  Cancel
  Propose(Int32, String)
  Edit
  Input(String)
  Preview
  Save
  Restore
  Reset
  Privacy
  Credit
  Receive
  Send
}

///|
fn initial() -> Model {
  {
    saved: { account: "", document: "", previous: "", revision: 0, },
    draft: "",
    input: "",
    editor: false,
    connected: false,
    waiting: false,
    hidden: false,
    credited: false,
    notice: "",
  }
}

///|
fn known(account : String) -> Bool {
  ["fresh", "daily", "mix"].contains(account)
}

///|
fn propose(m : Model, raw : String) -> Model {
  let candidate = home(m.saved.document, raw) catch {
    err =>
      return {
        ..m,
        waiting: false,
        notice: "草稿未通过检查 · " + err.to_string(),
      }
  }
  {
    ..m,
    draft: candidate.snapshot(),
    input: "",
    waiting: false,
    editor: false,
  }
}

///|
fn is_recording(document : String) -> Bool {
  let sample = home("", replay) catch { _ => return false }
  document == sample.snapshot()
}

///|
fn reduce(event : Event, model : Model) -> Model {
  let m = { ..model, notice: "", }
  let s = m.saved
  let free = m.draft == "" && !m.waiting && !m.editor
  match event {
    Choose(account) if known(account) && s.account == "" =>
      { ..m, saved: { ..s, account, }, }
    Replay if known(s.account) && free && s.document == "" => propose(m, replay)
    Replay if free && is_recording(s.document) => propose(m, edit_replay)
    Live => { ..m, connected: true, }
    Connect if free && m.connected && known(s.account) =>
      { ..m, waiting: true, }
    Cancel => { ..m, draft: "", input: "", editor: false, waiting: false, }
    Propose(rev, raw) if m.waiting && rev == s.revision => propose(m, raw)
    Edit if free && known(s.account) => { ..m, editor: true, }
    Input(input) if m.editor => { ..m, input, }
    Preview if m.editor => propose(m, m.input)
    Save if m.draft != "" =>
      {
        ..m,
        draft: "",
        saved: {
          ..s,
          document: m.draft,
          previous: s.document,
          revision: s.revision + 1,
        },
      }
    Restore if free && s.previous != "" =>
      {
        ..m,
        saved: {
          ..s,
          document: s.previous,
          previous: s.document,
          revision: s.revision + 1,
        },
      }
    Reset if free => { ..initial(), connected: m.connected, }
    Privacy => { ..m, hidden: !m.hidden, }
    Credit => { ..m, credited: !m.credited, }
    Receive => { ..m, notice: "收款演示 · 不生成真实地址", }
    Send => { ..m, notice: "转账演示 · 不签名或发送资产", }
    _ => model
  }
}

///|
fn recover(m : Model, saved : Saved) -> Model {
  if saved == initial().saved {
    return m
  }
  if !known(saved.account) ||
    saved.revision < 0 ||
    (saved.document != "" && validate("", saved.document) != "") ||
    (saved.previous != "" && validate("", saved.previous) != "") {
    return { ..m, notice: "已忽略无效的本地布局", }
  }
  { ..m, saved, }
}

///|
/// The wallet simulator persists only the selected fixture and confirmed views.
pub fn runtime() -> @core.Core[
  @core.Stored[Model, Saved],
  @core.StoredEvent[Event],
] {
  @ui.stored_app(
    @core.storage("dengui.wallet.home.v1", select=m => m.saved, restore=recover),
    init=() => @core.pure(initial()),
    update=(event, m) => @core.pure(reduce(event, m)),
    on_input=(id, value) => {
      match (id, value) {
        ("message", Text(s)) => Ok(Input(s))
        _ => Err("unexpected input")
      }
    },
    view=(m, status, _) => page(m, status),
    slices={
      "pairing": @core.Slice::select(
        (m, _) => if m.waiting { Some(m.saved) } else { None },
        state => {
          match state {
            None => Json::null()
            Some(s) =>
              {
                "account": s.account,
                "base": s.document,
                "revision": s.revision,
              }
          }
        },
      ),
    },
    key="wallet",
  )
}
