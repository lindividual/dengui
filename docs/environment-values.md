# Custom environment values

Declare one key per dependency at module scope. Separate keys remain independent
even with identical types and defaults. Import Dengui's core package as `@core`.

```mbt
let compact : @core.EnvironmentKey[Bool] = @core.EnvironmentKey::new(false)

fn example() -> Bool {
  let root = @core.Environment::default().setting(compact, true)
  let preview = root.scoped(compact, false, child => child.get(compact))
  root.get(compact) && !preview
}
```

Pass the environment into each component that needs it. A child inherits the
parent's bindings and can override selected keys with `setting` or `scoped`.
Siblings keep their original environment. `removing(key)` restores the key's
default. There is no implicit global context.

Use `EnvironmentKey::new(default)` for values with `Eq`. Equal writes preserve
the environment. Treat installed values as immutable and replace them to trigger
updates. Use `EnvironmentKey::service(default)` for functions or service objects.
Install a service once at the root. Every new installation invalidates that binding.
Selectors can read individual keys with `env.get(key)`.

Custom bindings are local to the running app. Host JSON updates retain them.
JSON snapshots and debug output omit their contents. Traces containing local
bindings support in-process replay only. Export is rejected to avoid silently
losing dependencies. Services are retained by reference, so use deterministic
test doubles for replay.

When constructing an environment literal, spread `@core.Environment::default()`
to include the new `values` field. UI capabilities never grant server permissions.
