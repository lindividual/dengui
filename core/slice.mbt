///|
pub(all) enum SlicePatch {
  Unchanged
  Patch(Json, String)
  Full(Json, String)
}

///|
/// A pure, named projection. Its dependency type stays inside the closure,
/// so projections with different keys can share one map.
pub struct Slice[Model] {
  priv evaluate : (Model, Environment) -> (Slice[Model], Json)?
  priv evaluate_wire : ((Model, Environment) -> (Slice[Model], String)?)?
  priv evaluate_patch : ((Model, Environment, Bool) -> (Slice[Model], SlicePatch)?)?
  priv materialize_wire : (() -> String)?
  priv encode_dgw2 : ((Dgw2StringTable) -> (Byte, Bytes)?)?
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
/// Like `Slice::select_with_wire`, plus structural diffing that emits an
/// incremental patch when only leaf values changed.
pub fn[Model, Key : Eq, Value] Slice::select_with_patch(
  select : (Model, Environment) -> Key,
  project : (Key) -> Value,
  render : (Value) -> Json,
  render_wire : (Value) -> String,
  diff_patch : (Value, Value, Bool) -> SlicePatch,
) -> Slice[Model] {
  slice_for_key_patch(select, project, render, render_wire, diff_patch, None, None, None)
}

///|
/// Like `Slice::select_with_patch`, plus zero-JSON `DGW2` screen/patch encoders
/// used by `Core::host_step_binary_v2`.
pub fn[Model, Key : Eq, Value] Slice::select_with_patch_dgw2(
  select : (Model, Environment) -> Key,
  project : (Key) -> Value,
  render : (Value) -> Json,
  render_wire : (Value) -> String,
  diff_patch : (Value, Value, Bool) -> SlicePatch,
  encode_screen : (Value, Dgw2StringTable) -> Bytes,
  encode_patch : (Value, Value, Dgw2StringTable) -> Bytes?,
) -> Slice[Model] {
  slice_for_key_patch(
    select,
    project,
    render,
    render_wire,
    diff_patch,
    Some((encode_screen, encode_patch)),
    None,
    None,
  )
}

///|
fn[Model, Key : Eq, Value] slice_for_key_patch(
  select : (Model, Environment) -> Key,
  project : (Key) -> Value,
  render : (Value) -> Json,
  render_wire : (Value) -> String,
  diff_patch : (Value, Value, Bool) -> SlicePatch,
  dgw2_hooks : ((Value, Dgw2StringTable) -> Bytes, (Value, Value, Dgw2StringTable) -> Bytes?)?,
  previous : (Key, Value)?,
  last_dgw2_prev : (Value, Bool)?,
) -> Slice[Model] {
  let make_next = fn(key : Key, value : Value, prev_for_dgw2 : (Value, Bool)?) {
    slice_for_key_patch(
      select,
      project,
      render,
      render_wire,
      diff_patch,
      dgw2_hooks,
      Some((key, value)),
      prev_for_dgw2,
    )
  }
  let materialize_wire = match previous {
    Some((_, old_val)) => Some(fn() { render_wire(old_val) })
    None => None
  }
  let encode_dgw2 : ((Dgw2StringTable) -> (Byte, Bytes)?)? = match
    (dgw2_hooks, previous) {
    (Some((enc_screen, enc_patch)), Some((_, cur_val))) =>
      Some(fn(st : Dgw2StringTable) {
        match last_dgw2_prev {
          Some((prev_val, true)) =>
            match enc_patch(prev_val, cur_val, st) {
              Some(bytes) => Some((dgw2_tag_slice_patch_bin, bytes))
              None => Some((dgw2_tag_slice_screen_bin, enc_screen(cur_val, st)))
            }
          _ => Some((dgw2_tag_slice_screen_bin, enc_screen(cur_val, st)))
        }
      })
    _ => None
  }
  let eval_impl = fn(model : Model, env : Environment, wire_only : Bool) -> (
    Slice[Model],
    SlicePatch,
  )? {
    let key = select(model, env)
    if previous is Some((old_key, _)) && old_key == key {
      return None
    }
    let val = project(key)
    match previous {
      None => {
        let j = if wire_only { Json::null() } else { render(val) }
        let w = render_wire(val)
        Some((make_next(key, val, Some((val, false))), Full(j, w)))
      }
      Some((_, old_val)) =>
        match diff_patch(old_val, val, wire_only) {
          Unchanged => Some((make_next(key, old_val, Some((old_val, false))), Unchanged))
          Patch(j, w) => Some((make_next(key, val, Some((old_val, true))), Patch(j, w)))
          Full(j, w) => Some((make_next(key, val, Some((val, false))), Full(j, w)))
        }
    }
  }
  {
    source: None,
    encode_dgw2,
    evaluate: fn(model, env) {
      match eval_impl(model, env, false) {
        None => None
        Some((next, Unchanged)) => Some((next, Json::null()))
        Some((next, Patch(j, _))) | Some((next, Full(j, _))) => Some((next, j))
      }
    },
    evaluate_wire: Some(fn(model, env) {
      match eval_impl(model, env, true) {
        None => None
        Some((next, Unchanged)) => Some((next, ""))
        Some((next, Patch(_, w))) | Some((next, Full(_, w))) => Some((next, w))
      }
    }),
    evaluate_patch: Some(eval_impl),
    materialize_wire,
  }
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
    evaluate_patch: None,
    materialize_wire: None,
    encode_dgw2: None,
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
    evaluate_patch: None,
    materialize_wire: None,
    encode_dgw2: None,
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
  let evaluate_patch = match self.evaluate_patch {
    None => None
    Some(eval_patch) =>
      Some(fn(model, env, wire_only) {
        match eval_patch(read(model), env, wire_only) {
          None => None
          Some((next, patch)) => Some((next.contramap(read), patch))
        }
      })
  }
  let encode_dgw2 = self.encode_dgw2
  {
    source: self.source,
    evaluate_wire,
    evaluate_patch,
    materialize_wire: self.materialize_wire,
    encode_dgw2,
    evaluate: (model, env) => {
      match (self.evaluate)(read(model), env) {
        None => None
        Some((next, value)) => Some((next.contramap(read), value))
      }
    },
  }
}
