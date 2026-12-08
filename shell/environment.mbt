///|
/// Typed host platform facts exposed to application view/layout policy. The
/// raw JSON is still kept for the debug bridge; the shared core parser is the
/// production consumer-facing projection so native and web shells cannot drift.

///|
pub fn parse_environment(json : String) -> @core.Environment {
  @core.parse_environment(json)
}

///|
let typed_environment : Ref[@core.Environment] = {
  val: @core.Environment::default(),
}

///|
/// Current typed platform facts. Application `view` functions may read this
/// at render time; platform-info updates invalidate the tree explicitly.
pub fn environment() -> @core.Environment {
  typed_environment.val
}

///|
fn update_platform_info(json : String) -> Unit {
  if json != platform_info.val {
    platform_info.val = json
    typed_environment.val = parse_environment(json)
    invalidate()
  }
}
