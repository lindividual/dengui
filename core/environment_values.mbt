///|
/// A typed, process-local key. Declare it once at module scope and reuse it.
/// Two separately created keys always refer to different values.
pub struct EnvironmentKey[T] {
  priv identity : @ref.Ref[Unit]
  priv slot : @ref.Ref[T?]
  priv fallback : T
  priv equals : ((T, T) -> Bool)?
}

///|
/// Create a value key. Equal writes preserve the current environment.
/// Example: let compact = @core.EnvironmentKey::new(false)
pub fn[T : Eq] EnvironmentKey::new(default_value : T) -> EnvironmentKey[T] {
  {
    identity: @ref.Ref(()),
    slot: @ref.Ref(None),
    fallback: default_value,
    equals: Some((a, b) => a == b),
  }
}

///|
/// Create a key for services or callbacks without Eq. Every explicit
/// installation invalidates the old binding, even for the same instance.
/// Example: let label = @core.EnvironmentKey::service((n : Int) => n.to_string())
pub fn[T] EnvironmentKey::service(default_value : T) -> EnvironmentKey[T] {
  {
    identity: @ref.Ref(()),
    slot: @ref.Ref(None),
    fallback: default_value,
    equals: None,
  }
}

///|
// The key and binding share a private, typed slot. Matching the identity
// comes first. A read performs just one internal write and take, with no
// user callback in between. The slot never owns a long-lived reference.
// This supports closures without casts, serialization or a global registry.
priv struct EnvBinding {
  identity : @ref.Ref[Unit]
  deliver : () -> Unit
  same : (EnvBinding) -> Bool
}

///|
fn[T] EnvironmentKey::read(self : EnvironmentKey[T], binding : EnvBinding) -> T {
  (binding.deliver)()
  let value = self.slot.val
  self.slot.val = None
  value.unwrap()
}

///|
/// Immutable application bindings. Host JSON and diagnostics omit all values.
pub struct EnvironmentValues {
  priv bindings : Array[EnvBinding]
}

///|
fn EnvironmentValues::empty() -> EnvironmentValues {
  { bindings: [], }
}

///|
fn EnvironmentValues::lookup(
  self : EnvironmentValues,
  id : @ref.Ref[Unit],
) -> EnvBinding? {
  for b in self.bindings {
    if physical_equal(b.identity, id) {
      return Some(b)
    }
  }
  None
}

///|
pub impl Eq for EnvironmentValues with fn equal(a, b) {
  if physical_equal(a, b) {
    return true
  }
  if a.bindings.length() != b.bindings.length() {
    return false
  }
  for entry in a.bindings {
    guard b.lookup(entry.identity) is Some(other) else { return false }
    if !physical_equal(entry, other) && !(entry.same)(other) {
      return false
    }
  }
  true
}

///|
pub impl @debug.Debug for EnvironmentValues with fn to_repr(self) {
  @debug.Repr(self.bindings.length())
}

///|
/// Resolve the nearest binding or the key's default.
/// Example: env.get(compact)
pub fn[T] Environment::get(self : Environment, key : EnvironmentKey[T]) -> T {
  match self.values.lookup(key.identity) {
    Some(binding) => key.read(binding)
    None => key.fallback
  }
}

///|
/// Return a child environment. The parent and siblings remain unchanged.
/// Example: let child = env.setting(compact, true)
pub fn[T] Environment::setting(
  self : Environment,
  key : EnvironmentKey[T],
  value : T,
) -> Environment {
  if key.equals is Some(eq) {
    if eq(value, key.fallback) {
      return self.removing(key)
    }
    if self.values.lookup(key.identity) is Some(current) &&
      eq(value, key.read(current)) {
      return self
    }
  }
  let binding : EnvBinding = {
    identity: key.identity,
    deliver: () => key.slot.val = Some(value),
    same: other => {
      match key.equals {
        Some(eq) => eq(value, key.read(other))
        None => false
      }
    },
  }
  let bindings = self.values.bindings.filter(b => {
    !physical_equal(b.identity, key.identity)
  })
  bindings.push(binding)
  { ..self, values: { bindings, }, }
}

///|
/// Return a copy using this key's default again.
/// Example: let reset = child.removing(compact)
pub fn[T] Environment::removing(
  self : Environment,
  key : EnvironmentKey[T],
) -> Environment {
  if self.values.lookup(key.identity) is None {
    return self
  }
  let bindings = self.values.bindings.filter(b => {
    !physical_equal(b.identity, key.identity)
  })
  { ..self, values: { bindings, }, }
}

///|
/// Render a subtree with a local override. Pass the child to descendants.
/// Example: env.scoped(compact, true, child => render(child))
pub fn[T, R] Environment::scoped(
  self : Environment,
  key : EnvironmentKey[T],
  value : T,
  content : (Environment) -> R raise?,
) -> R raise? {
  content(self.setting(key, value))
}
