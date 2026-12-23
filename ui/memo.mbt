///|
/// Single-entry dependency-keyed memoization cell for skipping redundant
/// subtree construction (`UiSection`, `UiGroup`, `Array[UiItem]`, `UiNode`)
/// when the dependency slice of model state has not changed.
pub struct UiMemo[Dep, Out] {
  priv mut cached : (Dep, Out)?
}

///|
/// Create an empty single-entry memo cell.
pub fn[Dep, Out] UiMemo::new() -> UiMemo[Dep, Out] {
  { cached: None }
}

///|
/// Return the cached value when `dep` equals the previously memoized
/// dependency; otherwise evaluate `build`, cache the result, and return it.
pub fn[Dep : Eq, Out] UiMemo::get(
  self : UiMemo[Dep, Out],
  dep : Dep,
  build : () -> Out,
) -> Out {
  match self.cached {
    Some((prev, out)) if prev == dep => out
    _ => {
      let out = build()
      self.cached = Some((dep, out))
      out
    }
  }
}

///|
/// Clear the cached entry.
pub fn[Dep, Out] UiMemo::invalidate(self : UiMemo[Dep, Out]) -> Unit {
  self.cached = None
}

///|
/// Bounded multi-entry memoization cache keyed by stable subtree ID
/// (e.g. list item ID, card ID, or tab route). When capacity is reached,
/// the oldest inserted key is evicted so long-running sessions stay bounded.
pub struct UiKeyedMemo[Key, Dep, Out] {
  priv max_entries : Int
  priv entries : Map[Key, (Dep, Out)]
  priv order : Array[Key]
}

///|
/// Create a bounded keyed memo cache. `max_entries` is clamped to at least 1.
pub fn[Key : Eq + Hash, Dep, Out] UiKeyedMemo::new(
  max_entries~ : Int = 256,
) -> UiKeyedMemo[Key, Dep, Out] {
  {
    max_entries: if max_entries < 1 { 1 } else { max_entries },
    entries: Map([]),
    order: [],
  }
}

///|
/// Return the cached subtree for `key` if its stored dependency equals `dep`;
/// otherwise compute `build`, update the entry, and evict the oldest key when
/// capacity is exceeded.
pub fn[Key : Eq + Hash, Dep : Eq, Out] UiKeyedMemo::get(
  self : UiKeyedMemo[Key, Dep, Out],
  key : Key,
  dep : Dep,
  build : () -> Out,
) -> Out {
  match self.entries.get(key) {
    Some((prev_dep, out)) if prev_dep == dep => out
    existing => {
      let out = build()
      if existing is None {
        while self.order.length() >= self.max_entries {
          let evicted = self.order.remove(0)
          self.entries.remove(evicted)
        }
        self.order.push(key)
      }
      self.entries[key] = (dep, out)
      out
    }
  }
}

///|
/// Return the number of currently cached entries.
pub fn[Key, Dep, Out] UiKeyedMemo::length(
  self : UiKeyedMemo[Key, Dep, Out],
) -> Int {
  self.entries.length()
}

///|
/// Remove all cached entries.
pub fn[Key, Dep, Out] UiKeyedMemo::clear(
  self : UiKeyedMemo[Key, Dep, Out],
) -> Unit {
  self.entries.clear()
  self.order.clear()
}
