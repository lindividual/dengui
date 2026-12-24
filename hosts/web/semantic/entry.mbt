///|
#export_name("createSession")
pub fn create_session() -> @ui.UiSession {
  @ui.UiSession::new()
}

///|
#export_name("clearScreen")
pub fn clear_screen(session : @ui.UiSession) -> Unit {
  session.clear()
}

///|
fn error_response(message : String) -> String {
  Json::object({ "ok": Json::boolean(false), "error": Json::string(message) }).stringify()
}

///|
#export_name("presentScreen")
pub fn present_screen(session : @ui.UiSession, raw : String) -> String {
  let parsed = @json.parse(raw) catch {
    _ => return error_response("invalid screen JSON")
  }
  match session.present_json(parsed) {
    Err(msg) => error_response(msg)
    Ok(_) => session.command({ "cmd": "state" }).stringify()
  }
}

///|
#export_name("uiCommand")
pub fn ui_command(session : @ui.UiSession, raw : String) -> String {
  let parsed = @json.parse(raw) catch {
    _ => return error_response("invalid command JSON")
  }
  session.command(parsed).stringify()
}

///|
#export_name("uiRowCommand")
pub fn ui_row_command(
  session : @ui.UiSession,
  raw : String,
  row : String,
) -> String {
  let input = @json.parse(raw) catch {
    _ => return error_response("invalid command JSON")
  }
  let item = @json.parse(row) catch {
    _ => return error_response("invalid row JSON")
  }
  session.command(input, read_row=fn(_, _, _) { Ok(item) }).stringify()
}

///|
#export_name("uiRowsCommand")
pub fn ui_rows_command(
  session : @ui.UiSession,
  raw : String,
  read : (String, Int32, Int32, Int32) -> String,
) -> String {
  let input = @json.parse(raw) catch {
    _ => return error_response("invalid command JSON")
  }
  guard input is { "cmd": "rows", .. } ||
    input is { "cmd": "actions", "key": _, .. } else {
    return error_response("expected rows command")
  }
  session
  .command(input, read_page=fn(key, offset, limit, generation) {
    let raw = read(key, offset, limit, generation.unwrap_or(0))
    let page = @json.parse(raw) catch { _ => return Err("invalid page JSON") }
    Ok(page)
  })
  .stringify()
}
