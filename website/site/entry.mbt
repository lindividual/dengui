///|
/// The same sample sources drive the build-time Wasm previews and the editor.
#export_name("configure")
pub fn configure(raw : String, preference : String) -> Unit {
  let samples : Array[Sample] = @json.from_json(
    @json.parse(raw) catch {
      _ => abort("Invalid samples")
    },
  ) catch {
    _ => abort("Invalid sample definition")
  }
  @bridge.register_core(runtime(samples, preference))
}

///|
#export_name("dismissEvent")
pub fn dismiss_event() -> String {
  Json(@ui.ui_event(Event::Dismiss).event_json.unwrap()).stringify()
}

///|
#export_name("deng_snapshot")
pub fn snapshot() -> String {
  @bridge.snapshot()
}

///|
#export_name("deng_dispatch")
pub fn dispatch(raw : String) -> String {
  @bridge.dispatch(raw)
}

///|
#export_name("deng_resolve")
pub fn resolve(id : Int32, raw : String) -> String {
  @bridge.resolve(id, raw)
}

///|
#export_name("deng_set_env")
pub fn set_env(raw : String) -> String {
  @bridge.set_env(raw)
}

///|
#export_name("deng_rows")
pub fn rows(
  key : String,
  offset : Int32,
  limit : Int32,
  generation : Int32,
) -> String {
  @bridge.read_rows(key, offset, limit, generation)
}

///|
#export_name("deng_debug")
pub fn debug(raw : String) -> String {
  @bridge.debug(raw)
}

///|
#export_name("sectionEvent")
pub fn section_event(id : String) -> String {
  Json(@ui.ui_event(Event::ScrollTo(id)).event_json.unwrap()).stringify()
}
