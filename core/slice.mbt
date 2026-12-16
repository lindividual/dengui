///|
/// A pure, named projection. Its dependency type stays inside the closure,
/// so projections with different keys can share one map.
pub struct Slice[Model] {
  priv evaluate : (Model, Environment) -> (Slice[Model], Json)?
  priv evaluate_wire : ((Model, Environment) -> (Slice[Model], String)?)?
  priv source : RowSource?
}

///|
/// Recompute only when the selected immutable input changes. Include every
/// dependency (including locale or size class) in the input to render.
///
/// ```mbt check
/// test {
///   let _ : @core.Slice[Int32] = @core.Slice::select(
///     fn(count, env) { (count, env.locale) },
///     fn(input) { Json::string(input.1 + "=" + input.0.to_string()) },
///   )
/// }
/// ```
pub fn[Model, Key : Eq] Slice::select(
  select : (Model, Environment) -> Key,
  render : (Key) -> Json,
) -> Slice[Model] {
  slice_for_key(select, render, None)
}

///|
/// Like `Slice::select`, plus a pre-encoded wire JSON serializer used on `Core::host_step`.
/// Both callbacks must produce identical JSON for every input key.
pub fn[Model, Key : Eq] Slice::select_with_wire(
  select : (Model, Environment) -> Key,
  render : (Key) -> Json,
  render_wire : (Key) -> String,
) -> Slice[Model] {
  slice_for_key_wire(select, render, render_wire, None)
}

///|
// Return a new continuation on a miss. No mutable cache escapes into a
// second Core or crosses a checkpoint boundary during trace replay.
fn[Model, Key : Eq] slice_for_key(
  select : (Model, Environment) -> Key,
  render : (Key) -> Json,
  previous : Key?,
) -> Slice[Model] {
  {
    source: None,
    evaluate_wire: None,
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
fn[Model, Key : Eq] slice_for_key_wire(
  select : (Model, Environment) -> Key,
  render : (Key) -> Json,
  render_wire : (Key) -> String,
  previous : Key?,
) -> Slice[Model] {
  {
    source: None,
    evaluate: fn(model, env) {
      let key = select(model, env)
      if previous is Some(old) && old == key {
        None
      } else {
        Some(
          (
            slice_for_key_wire(select, render, render_wire, Some(key)),
            render(key),
          ),
        )
      }
    },
    evaluate_wire: Some(fn(model, env) {
      let key = select(model, env)
      if previous is Some(old) && old == key {
        None
      } else {
        Some(
          (
            slice_for_key_wire(select, render, render_wire, Some(key)),
            render_wire(key),
          ),
        )
      }
    }),
  }
}

///|
/// Add fixed, dependency-tracked slices alongside dynamic spec.view_slices.
/// Fixed names take precedence. When mirror is true the complete slice map
/// serves as the ViewModel, including before the first snapshot.
///
/// ```mbt check
/// test {
///   let spec : @core.AppSpec[Int32, Int32] = @core.AppSpec::new(
///     init=fn() { @core.pure(0) },
///     update=fn(n, _) { @core.pure(n) },
///     view_model=fn(_, _) { Json::null() },
///     decode_event=fn(_) { Err("typed only") },
///   )
///   let core = @core.Core::with_slices(
///     spec,
///     { "even": @core.Slice::select(fn(n, _) { n % 2 == 0 }, Json::boolean) },
///     mirror=true,
///   )
///   ignore(core.snapshot())
///   assert_false(core.dispatch(2).changed)
/// }
/// ```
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
/// Use a child model's projection in a larger application. Preserve the
/// child's dependency cache, including lazy row sources and generations.
pub fn[Child, Parent] Slice::contramap(
  self : Slice[Child],
  read : (Parent) -> Child,
) -> Slice[Parent] {
  let evaluate_wire = match self.evaluate_wire {
    None => None
    Some(eval_wire) =>
      Some(fn(model, env) {
        match eval_wire(read(model), env) {
          None => None
          Some((next, wire)) => Some((next.contramap(read), wire))
        }
      })
  }
  {
    source: self.source,
    evaluate_wire,
    evaluate: (model, env) => {
      match (self.evaluate)(read(model), env) {
        None => None
        Some((next, value)) => Some((next.contramap(read), value))
      }
    },
  }
}
