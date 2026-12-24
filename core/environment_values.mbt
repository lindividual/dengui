///|
struct EnvironmentKey[T] {
  identity : @ref.Ref[Unit]
  slot : @ref.Ref[T?]
  fallback : T
  equals : ((T, T) -> Bool)?
}

///|
pub fn[T : Eq] EnvironmentKey::new(default_value : T) -> EnvironmentKey[T] {
  {
    identity: @ref.Ref(()),
    slot: @ref.Ref(None),
    fallback: default_value,
    equals: Some((a, b) => a == b),
  }
}

///|
pub fn[T] EnvironmentKey::service(default_value : T) -> EnvironmentKey[T] {
  {
    identity: @ref.Ref(()),
    slot: @ref.Ref(None),
    fallback: default_value,
    equals: None,
  }
}

///|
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
struct EnvironmentValues {
  bindings : Array[EnvBinding]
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
pub fn[T] Environment::get(self : Environment, key : EnvironmentKey[T]) -> T {
  match self.values.lookup(key.identity) {
    Some(binding) => key.read(binding)
    None => key.fallback
  }
}

///|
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
pub fn[T, R] Environment::scoped(
  self : Environment,
  key : EnvironmentKey[T],
  value : T,
  content : (Environment) -> R raise?,
) -> R raise? {
  content(self.setting(key, value))
}
