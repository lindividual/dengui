///|
/// Resolve named content in presentation order. Validate the whole binding
/// before invoking any renderer so incomplete screens cannot partly dispatch.
pub fn[T] bind(
  order : Array[String],
  bindings : Map[String, () -> T],
) -> Array[T]? {
  guard order.length() == bindings.length() else { return None }
  let seen : Map[String, Bool] = Map([])
  for name in order {
    guard bindings.contains(name) && !seen.contains(name) else { return None }
    seen[name] = true
  }
  Some(order.map(name => bindings[name]()))
}
