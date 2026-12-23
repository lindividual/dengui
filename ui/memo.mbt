///|
/// Cached subtree entry storing the last dependency hash and produced `UiNode`.
priv struct MemoEntry {
  deps_hash : UInt64
  node : UiNode
}

///|
/// Per-view memoization cache for skipping unchanged `UiNode` subtree builds.
/// When `deps_hash` matches the cached value for `key`, the stored `UiNode` is
/// returned without invoking `builder`.
pub struct UiMemoCache {
  priv entries : Map[String, MemoEntry]
  priv mut hit_count : Int
  priv mut miss_count : Int
}

///|
pub fn UiMemoCache::new() -> UiMemoCache {
  { entries: Map([]), hit_count: 0, miss_count: 0 }
}

///|
/// Memoize a `UiNode` subtree keyed by `key` and dependency hash `deps_hash`.
pub fn UiMemoCache::memo(
  self : UiMemoCache,
  key : String,
  deps_hash : UInt64,
  builder : () -> UiNode,
) -> UiNode {
  if self.entries.get(key) is Some(entry) && entry.deps_hash == deps_hash {
    self.hit_count += 1
    return entry.node
  }
  self.miss_count += 1
  let built = builder()
  self.entries[key] = { deps_hash, node: built }
  built
}

///|
/// Combine two dependency hashes deterministically (FNV-1a / splitmix mixing).
pub fn memo_hash_combine(seed : UInt64, value : UInt64) -> UInt64 {
  let mut h = seed ^ (value + 0x9e3779b97f4a7c15UL + (seed << 6) + (seed >> 2))
  h = (h ^ (h >> 30)) * 0xbf58476d1ce4e5b9UL
  h = (h ^ (h >> 27)) * 0x94d049bb133111ebUL
  h ^ (h >> 31)
}

///|
/// Hash a string into a deterministic 64-bit FNV-1a digest for `memo`.
pub fn memo_hash_string(s : String) -> UInt64 {
  let mut h = 0xcbf29ce484222325UL
  for ch in s {
    h = h ^ ch.to_int().to_uint64()
    h = h * 0x100000001b3UL
  }
  h
}

///|
/// Remove a single cached entry.
pub fn UiMemoCache::evict(self : UiMemoCache, key : String) -> Unit {
  self.entries.remove(key)
}

///|
/// Drop all cached entries whose keys are not present in `live_keys`.
pub fn UiMemoCache::prune(self : UiMemoCache, live_keys : Array[String]) -> Unit {
  let keep : Map[String, Bool] = Map([])
  for k in live_keys {
    keep[k] = true
  }
  let stale : Array[String] = []
  for k, _ in self.entries {
    if !keep.contains(k) {
      stale.push(k)
    }
  }
  for k in stale {
    self.entries.remove(k)
  }
}

///|
pub fn UiMemoCache::clear(self : UiMemoCache) -> Unit {
  self.entries.clear()
  self.hit_count = 0
  self.miss_count = 0
}

///|
pub fn UiMemoCache::hits(self : UiMemoCache) -> Int {
  self.hit_count
}

///|
pub fn UiMemoCache::misses(self : UiMemoCache) -> Int {
  self.miss_count
}

///|
pub fn UiMemoCache::size(self : UiMemoCache) -> Int {
  self.entries.length()
}

///|
let default_memo_cache : UiMemoCache = UiMemoCache::new()

///|
/// Convenience top-level memoization helper backed by the shared default cache.
pub fn memo(key : String, deps_hash : UInt64, builder : () -> UiNode) -> UiNode {
  default_memo_cache.memo(key, deps_hash, builder)
}

///|
/// Clear the shared default memoization cache.
pub fn reset_memo_cache() -> Unit {
  default_memo_cache.clear()
}
