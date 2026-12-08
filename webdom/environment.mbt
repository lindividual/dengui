///|
/// Typed platform facts for the web DOM shell.
///
/// The browser host pushes one JSON snapshot through `deng_platform_info` using
/// the same schema as Apple and Android. This module keeps the raw snapshot and
/// its typed projection inside the web shell; `WebDomApp` observes the revision
/// counter so fact updates invalidate exactly like native shell updates.
let web_platform_info : Ref[String] = { val: "{}", }

///|
let web_typed_environment : Ref[@core.Environment] = {
  val: @core.Environment::default(),
}

///|
let platform_environment_revision : Ref[Int64] = { val: 0L, }

///|
/// Current typed web platform facts for application view/layout policy.
pub fn environment() -> @core.Environment {
  web_typed_environment.val
}

///|
/// Raw host snapshot retained for validation/debugging. Applications should
/// consume `environment()` rather than parsing this JSON themselves.
pub fn platform_info() -> String {
  web_platform_info.val
}

///|
/// MoonBit-side entry used by DOM entry FFI wrappers and by tests. A whole
/// snapshot is the update unit; unchanged snapshots do not invalidate, matching
/// the native shell's platform-info update semantics.
pub fn set_platform_info(json : String) -> Unit {
  if json != web_platform_info.val {
    web_platform_info.val = json
    web_typed_environment.val = @core.parse_environment(json)
    platform_environment_revision.val = platform_environment_revision.val + 1L
  }
}
