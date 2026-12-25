///|
pub(all) enum SlicePatch {
  Unchanged
  Patch(Json)
  Full(Json)
}

///|
struct Slice[Model] {
  evaluate : (Model, Environment) -> (Slice[Model], Json)?
  evaluate_patch : ((Model, Environment) -> (Slice[Model], SlicePatch)?)?
  materialize : (() -> String)?
  source : RowSource?
}

///|
pub fn[Model, Key : Eq] Slice::select(
  select : (Model, Environment) -> Key,
  render : (Key) -> Json,
) -> Slice[Model] {
  slice_for_key(select, render, None)
}

///|
pub fn[Model, Key : Eq, Value] Slice::select_with_patch(
  select : (Model, Environment) -> Key,
  project : (Key) -> Value,
  render : (Value) -> Json,
  diff_patch : (Value, Value) -> SlicePatch,
) -> Slice[Model] {
  slice_for_key_patch(select, project, render, diff_patch, None)
}

///|
fn[Model, Key : Eq, Value] slice_for_key_patch(
  select : (Model, Environment) -> Key,
  project : (Key) -> Value,
  render : (Value) -> Json,
  diff_patch : (Value, Value) -> SlicePatch,
  previous : (Key, Value)?,
) -> Slice[Model] {
  let make_next = fn(key : Key, value : Value) {
    slice_for_key_patch(select, project, render, diff_patch, Some((key, value)))
  }
  let materialize = match previous {
    Some((_, old_val)) => Some(fn() { render(old_val).stringify() })
    None => None
  }
  let eval_impl = fn(
    model : Model,
    env : Environment,
  ) -> (Slice[Model], SlicePatch)? {
    let key = select(model, env)
    if previous is Some((old_key, _)) && old_key == key {
      return None
    }
    let val = project(key)
    match previous {
      None => Some((make_next(key, val), Full(render(val))))
      Some((_, old_val)) =>
        match diff_patch(old_val, val) {
          Unchanged => Some((make_next(key, old_val), Unchanged))
          Patch(j) => Some((make_next(key, val), Patch(j)))
          Full(j) => Some((make_next(key, val), Full(j)))
        }
    }
  }
  {
    source: None,
    evaluate: fn(model, env) {
      match eval_impl(model, env) {
        None => None
        Some((next, Unchanged)) => Some((next, Json::null()))
        Some((next, Patch(j))) | Some((next, Full(j))) => Some((next, j))
      }
    },
    evaluate_patch: Some(eval_impl),
    materialize,
  }
}

///|
fn[Model, Key : Eq] slice_for_key(
  select : (Model, Environment) -> Key,
  render : (Key) -> Json,
  previous : Key?,
) -> Slice[Model] {
  {
    source: None,
    evaluate_patch: None,
    materialize: None,
    evaluate: fn(model, env) {
      let key = select(model, env)
      if previous is Some(old) && old == key {
        None
      } else {
        Some((slice_for_key(select, render, Some(key)), render(key)))
      }
    },
  }
}

///|
pub fn[Model, Event] Core::with_slices(
  spec : AppSpec[Model, Event],
  slices : Map[String, Slice[Model]],
  mirror~ : Bool = false,
) -> Core[Model, Event] {
  let core = Core::create(spec, slices.copy(), mirror)
  if mirror {
    ignore(core.recompute_slices())
  }
  core
}

///|
pub fn[Child, Parent] Slice::contramap(
  self : Slice[Child],
  read : (Parent) -> Child,
) -> Slice[Parent] {
  let evaluate_patch = match self.evaluate_patch {
    None => None
    Some(eval_patch) =>
      Some(fn(model, env) {
        match eval_patch(read(model), env) {
          None => None
          Some((next, patch)) => Some((next.contramap(read), patch))
        }
      })
  }
  {
    source: self.source,
    evaluate_patch,
    materialize: self.materialize,
    evaluate: (model, env) => {
      match (self.evaluate)(read(model), env) {
        None => None
        Some((next, value)) => Some((next.contramap(read), value))
      }
    },
  }
}
