///|
fn make_app() -> @core.Runtime[@madolumo.MadolumoModel, @madolumo.MadolumoMsg] {
  @core.Runtime::new(
    @madolumo.MadolumoModel::new(),
    @madolumo.madolumo_update,
    @madolumo.madolumo_view,
  )
}

///|
test "initial screen is the signed out entry" {
  let rt = make_app()
  let ops = rt.start()
  let mut input_count = 0
  let mut button_count = 0
  for op in ops {
    if op is @core.Op::Create(kind=Button, ..) {
      button_count = button_count + 1
    }
    if op is @core.Op::Create(kind=TextInput, ..) {
      input_count = input_count + 1
    }
  }
  assert_eq(rt.get_model().stage, @madolumo.Stage::SignedOut)
  assert_eq(button_count, 1)
  assert_eq(input_count, 0)
}

///|
test "sign in reaches the chat home with seeded threads" {
  let rt = make_app()
  ignore(rt.start())
  rt.dispatch(@madolumo.MadolumoMsg::SignInDemo)
  ignore(rt.drain())
  assert_eq(rt.get_model().stage, @madolumo.Stage::SignedIn)
  assert_eq(rt.get_model().tab, @madolumo.HomeTab::Chats)
  assert_eq(rt.get_model().threads.length(), 3)
}

///|
test "opening a thread clears its unread count" {
  let rt = make_app()
  ignore(rt.start())
  rt.dispatch(@madolumo.MadolumoMsg::SignInDemo)
  rt.dispatch(@madolumo.MadolumoMsg::OpenThread("bot_lumo"))
  ignore(rt.drain())
  assert_eq(rt.get_model().open_peer, Some("bot_lumo"))
  assert_eq(rt.get_model().threads[0].unread, 0)
}

///|
test "sending appends to the open thread and clears the draft" {
  let rt = make_app()
  ignore(rt.start())
  rt.dispatch(@madolumo.MadolumoMsg::SignInDemo)
  rt.dispatch(@madolumo.MadolumoMsg::OpenThread("bot_lumo"))
  rt.dispatch(@madolumo.MadolumoMsg::EditDraft("我一会儿到。"))
  ignore(rt.drain())
  rt.dispatch(@madolumo.MadolumoMsg::Send)
  ignore(rt.drain())
  let model = rt.get_model()
  assert_eq(model.draft, "")
  assert_eq(model.threads[0].messages.length(), 4)
  assert_eq(model.threads[0].messages[3].body, "我一会儿到。")
  assert_eq(model.threads[0].messages[3].outgoing, true)
  assert_eq(model.threads[0].last, "我一会儿到。")
}

///|
test "empty draft does not send" {
  let rt = make_app()
  ignore(rt.start())
  rt.dispatch(@madolumo.MadolumoMsg::SignInDemo)
  rt.dispatch(@madolumo.MadolumoMsg::OpenThread("bot_lumo"))
  rt.dispatch(@madolumo.MadolumoMsg::EditDraft("   "))
  rt.dispatch(@madolumo.MadolumoMsg::Send)
  ignore(rt.drain())
  assert_eq(rt.get_model().threads[0].messages.length(), 3)
}

///|
test "back returns home and tab switch reaches profile" {
  let rt = make_app()
  ignore(rt.start())
  rt.dispatch(@madolumo.MadolumoMsg::SignInDemo)
  rt.dispatch(@madolumo.MadolumoMsg::OpenThread("user_alan"))
  rt.dispatch(@madolumo.MadolumoMsg::CloseThread)
  rt.dispatch(@madolumo.MadolumoMsg::SelectTab(@madolumo.HomeTab::Me))
  ignore(rt.drain())
  assert_eq(rt.get_model().open_peer, None)
  assert_eq(rt.get_model().tab, @madolumo.HomeTab::Me)
}
