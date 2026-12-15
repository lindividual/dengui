///|
/// Identity belongs to a visit, not to its route. Two occurrences of the
/// same detail can therefore have different scroll positions.
#derive(Eq, Debug)
pub struct Entry[R] {
  id : Int32
  route : R
}

///|
#derive(Eq, Debug)
pub enum Change {
  Initial
  Forward
  Backward
  Replaced
  Switched
  Presented
  Dismissed
  Restored
}

///|
/// Persistent value. Paths include their permanent root. Treat T, R and S
/// as immutable data. No route payload is sent to a host by default.
#derive(Eq, Debug)
pub struct Navigation[T, R, S] {
  priv tabs : Array[(T, Array[Entry[R]])]
  priv index : Int32
  sheet : S?
  version : Int32
  change : Change
}

///|
/// Start a single stack. Add other roots before presenting it.
pub fn[T, R, S] Navigation::new(
  tab : T,
  root : R,
  seed~ : Int32 = 1,
) -> Navigation[T, R, S] {
  {
    tabs: [(tab, [{ id: seed, route: root, }])],
    index: 0,
    sheet: None,
    version: seed,
    change: Initial,
  }
}

///|
fn[T : Eq, R, S] Navigation::find(
  self : Navigation[T, R, S],
  tab : T,
) -> Int32? {
  for i, item in self.tabs {
    if item.0 == tab {
      return Some(i)
    }
  }
  None
}

///|
pub fn[T : Eq, R, S] Navigation::add_tab(
  self : Navigation[T, R, S],
  tab : T,
  root : R,
) -> Navigation[T, R, S] {
  guard self.find(tab) is None else { return self }
  let tabs = self.tabs.copy()
  let version = self.version + 1
  tabs.push((tab, [{ id: version, route: root, }]))
  { ..self, tabs, version, }
}

///|
pub fn[T, R, S] Navigation::selected(self : Navigation[T, R, S]) -> T {
  self.tabs[self.index].0
}

///|
pub fn[T, R, S] Navigation::current(self : Navigation[T, R, S]) -> Entry[R] {
  self.tabs[self.index].1.last().unwrap()
}

///|
/// A defensive copy, including the selected root.
pub fn[T, R, S] Navigation::path(self : Navigation[T, R, S]) -> Array[Entry[R]] {
  self.tabs[self.index].1.copy()
}

///|
pub fn[T, R, S] Navigation::depth(self : Navigation[T, R, S]) -> Int32 {
  self.tabs[self.index].1.length() - 1
}

///|
pub fn[T, R, S] Navigation::can_go_back(self : Navigation[T, R, S]) -> Bool {
  self.sheet is Some(_) || self.depth() > 0
}

///|
fn[T, R, S] Navigation::store(
  self : Navigation[T, R, S],
  path : Array[Entry[R]],
  change : Change,
  version : Int32,
) -> Navigation[T, R, S] {
  let tabs = self.tabs.copy()
  tabs[self.index] = (self.selected(), path)
  { ..self, tabs, change, version, }
}

///|
/// Change page data in place without reissuing a navigation transition.
pub fn[T, R, S] Navigation::update(
  self : Navigation[T, R, S],
  route : R,
) -> Navigation[T, R, S] {
  let next = self.path()
  next[self.depth()] = { id: self.current().id, route, }
  self.store(next, self.change, self.version)
}

///|
pub fn[T, R, S] Navigation::push(
  self : Navigation[T, R, S],
  route : R,
) -> Navigation[T, R, S] {
  guard self.sheet is None else { return self }
  let next = self.path()
  next.push({ id: self.version + 1, route, })
  self.store(next, Forward, self.version + 1)
}

///|
/// A replacement is a new visit. A root cannot be replaced.
pub fn[T, R, S] Navigation::replace(
  self : Navigation[T, R, S],
  route : R,
) -> Navigation[T, R, S] {
  guard self.sheet is None && self.depth() > 0 else { return self }
  let next = self.path()
  next[self.depth()] = { id: self.version + 1, route, }
  self.store(next, Replaced, self.version + 1)
}

///|
pub fn[T, R, S] Navigation::pop(
  self : Navigation[T, R, S],
) -> Navigation[T, R, S] {
  guard self.sheet is None && self.depth() > 0 else { return self }
  let next = self.path()
  ignore(next.pop())
  self.store(next, Backward, self.version + 1)
}

///|
/// Commit a host pop to an existing ancestor in the same rendered stack.
pub fn[T, R, S] Navigation::pop_to(
  self : Navigation[T, R, S],
  id : Int32,
  expected~ : Int32,
) -> Navigation[T, R, S] {
  guard expected == self.version && self.sheet is None else { return self }
  let path = self.path()
  while path.length() > 1 {
    ignore(path.pop())
    if path.last().unwrap().id == id {
      return self.store(path, Backward, self.version + 1)
    }
  }
  self
}

///|
/// Clear only the selected path, preserving other tabs.
pub fn[T, R, S] Navigation::reset(
  self : Navigation[T, R, S],
) -> Navigation[T, R, S] {
  guard self.sheet is None && self.depth() > 0 else { return self }
  self.store([self.tabs[self.index].1[0]], Backward, self.version + 1)
}

///|
pub fn[T : Eq, R, S] Navigation::select(
  self : Navigation[T, R, S],
  tab : T,
) -> Navigation[T, R, S] {
  guard self.sheet is None &&
    self.find(tab) is Some(index) &&
    index != self.index else {
    return self
  }
  { ..self, index, version: self.version + 1, change: Switched, }
}

///|
pub fn[T, R, S] Navigation::present(
  self : Navigation[T, R, S],
  sheet : S,
) -> Navigation[T, R, S] {
  guard self.sheet is None else { return self }
  { ..self, sheet: Some(sheet), version: self.version + 1, change: Presented, }
}

///|
pub fn[T, R, S] Navigation::dismiss(
  self : Navigation[T, R, S],
) -> Navigation[T, R, S] {
  guard self.sheet is Some(_) else { return self }
  { ..self, sheet: None, version: self.version + 1, change: Dismissed, }
}

///|
/// Use expected for callbacks from a rendered host or a delayed gesture.
pub fn[T, R, S] Navigation::back(
  self : Navigation[T, R, S],
  expected? : Int32,
) -> Navigation[T, R, S] {
  if expected is Some(v) && v != self.version {
    return self
  }
  if self.sheet is Some(_) {
    self.dismiss()
  } else {
    self.pop()
  }
}

///|
/// Restore, deep-link or propose a path above an existing tab root. Reject
/// the entire intent if stale, blocked or denied. Validation sees each parent
/// and child. Inputs do not include the root, a sheet or an executable action.
pub fn[T : Eq, R, S] Navigation::open_path(
  self : Navigation[T, R, S],
  tab : T,
  routes : Array[R],
  expected~ : Int32,
  allow~ : (T, R, R) -> Bool,
) -> Navigation[T, R, S]? {
  guard self.version == expected &&
    self.sheet is None &&
    routes.length() <= 64 &&
    self.find(tab) is Some(index) else {
    return None
  }
  let path = [self.tabs[index].1[0]]
  let mut version = self.version + 1
  for route in routes.copy() {
    guard allow(tab, path.last().unwrap().route, route) else { return None }
    path.push({ id: version, route, })
    version += 1
  }
  let selected = { ..self, index, }
  Some(selected.store(path, Restored, version))
}

///|
/// Structural host projection only. Do not serialize application routes into
/// browser history, logs or native restoration bundles.
#derive(Eq, Debug, ToJson, FromJson)
pub struct Projection {
  version : Int32
  path : Array[Int32]
  retained : Array[Int32]
  presented : Bool
  tab : Int32
}

///|
pub fn Projection::valid(self : Projection) -> Bool {
  guard self.tab >= 0 &&
    !self.path.is_empty() &&
    self.path.length() <= 65 &&
    self.retained.length() >= self.path.length() &&
    self.retained.length() <= 1024 else {
    return false
  }
  let retained_ids : Map[Int32, Bool] = Map([])
  for id in self.retained {
    if retained_ids.contains(id) {
      return false
    }
    retained_ids[id] = true
  }
  let path_ids : Map[Int32, Bool] = Map([])
  for id in self.path {
    if path_ids.contains(id) || !retained_ids.contains(id) {
      return false
    }
    path_ids[id] = true
  }
  true
}

///|
pub fn Projection::read(value : Json) -> Result[Projection?, String] {
  guard value is Object(obj) else { return Ok(None) }
  match obj.get("route") {
    None => Ok(None)
    Some(raw) => {
      let projection : Projection = @json.from_json(raw) catch {
        _ => return Err("invalid route projection")
      }
      if projection.valid() {
        Ok(Some(projection))
      } else {
        Err("invalid route projection")
      }
    }
  }
}

///|
pub fn[T, R, S] Navigation::projection(
  self : Navigation[T, R, S],
) -> Projection {
  let ids = []
  for pair in self.tabs {
    for entry in pair.1 {
      ids.push(entry.id)
    }
  }
  {
    version: self.version,
    path: self.tabs[self.index].1.map(e => e.id),
    retained: ids,
    presented: self.sheet is Some(_),
    tab: self.index,
  }
}
