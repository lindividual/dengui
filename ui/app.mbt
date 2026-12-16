///|
/// Build a typed semantic application. Publish the page as the "main" slice
/// by default. `view` must be pure and the model immutable: matching models
/// and environments keep the previous page without rendering or encoding it.
/// For large models use `app_with_selector` to declare narrower dependencies.
/// The page key takes precedence over any additional slices of the same name.
///
/// ```mbt check
/// test {
///   let runtime : @core.Core[Int32, Int32] = @ui.app(
///     init=() => @core.pure(0),
///     update=(delta, count) => @core.pure(count + delta),
///     view=(count, _) => @ui.ui_page("count", Literal(count.to_string()), []),
///   )
///   assert_eq(runtime.snapshot().changed_slices, ["main"])
///   assert_eq(runtime.dispatch(0).changed_slices, [])
/// }
/// ```
pub fn[Model : Eq, Event : FromJson] app(
  init~ : () -> @core.UpdateResult[Model, Event],
  update~ : (Event, Model) -> @core.UpdateResult[Model, Event],
  view~ : (Model, @core.Environment) -> UiLayout,
  on_edit? : (String, String) -> Result[Event, String],
  on_edit_area? : (String, String) -> Result[Event, String],
  subscriptions~ : (Model, @core.Environment) -> Array[@core.Sub[Event]] = (
    _,
    _,
  ) => [],
  key~ : String = "main",
  slices~ : Map[String, @core.Slice[Model]] = {},
) -> @core.Core[Model, Event] {
  app_with_selector(
    init~,
    update~,
    select=(model, env) => (model, env),
    view=input => view(input.0, input.1).place_navigation(input.1),
    on_edit?,
    on_edit_area?,
    subscriptions~,
    key~,
    slices~,
  )
}

///|
/// Build a page from a small immutable part of the model and environment.
/// Only the selected value requires `Eq`. The view receives exactly this
/// input, so it cannot accidentally read model fields missing from its key.
/// Subscriptions and indexed row sources keep their independent inputs.
///
/// ```mbt check
/// test {
///   let core : @core.Core[(String, Int32), Int32] = @ui.app_with_selector(
///     init=() => @core.pure(("Inbox", 0)),
///     update=(tick, m) => @core.pure((m.0, tick)),
///     select=(m, env) => (m.0, env.is_compact()),
///     view=input => {
///       @ui.ui_page(
///         "inbox",
///         Literal(input.0),
///         [],
///         title_mode=if input.1 { Inline } else { Large },
///       )
///     },
///   )
///   ignore(core.snapshot())
///   assert_false(core.dispatch(1).changed)
///   assert_eq(core.model().1, 1)
/// }
/// ```
pub fn[Model, Event : FromJson, Input : Eq] app_with_selector(
  init~ : () -> @core.UpdateResult[Model, Event],
  update~ : (Event, Model) -> @core.UpdateResult[Model, Event],
  select~ : (Model, @core.Environment) -> Input,
  view~ : (Input) -> UiLayout,
  on_edit? : (String, String) -> Result[Event, String],
  on_edit_area? : (String, String) -> Result[Event, String],
  subscriptions~ : (Model, @core.Environment) -> Array[@core.Sub[Event]] = (
    _,
    _,
  ) => [],
  key~ : String = "main",
  slices~ : Map[String, @core.Slice[Model]] = {},
) -> @core.Core[Model, Event] {
  let spec = ui_spec(init~, update~, on_edit?, on_edit_area?, subscriptions~)
  let selectors = slices.copy()
  selectors[key] = @core.Slice::select_with_wire(
    select,
    input => view(input).to_json_value(),
    input => view(input).to_json_string(),
  )
  @core.Core::with_slices(spec, selectors)
}

///|
fn[Model, Event : FromJson] ui_spec(
  init~ : () -> @core.UpdateResult[Model, Event],
  update~ : (Event, Model) -> @core.UpdateResult[Model, Event],
  on_edit? : (String, String) -> Result[Event, String],
  on_edit_area? : (String, String) -> Result[Event, String],
  subscriptions~ : (Model, @core.Environment) -> Array[@core.Sub[Event]],
) -> @core.AppSpec[Model, Event] {
  @core.AppSpec::new(
    init~,
    update~,
    subscriptions~,
    view_model=(_, _) => Json::object({}),
    decode_event=input => {
      match (on_edit, on_edit_area) {
        (None, None) => decode_event(input)
        _ =>
          decode_form_event(
            input,
            on_edit.unwrap_or((_, _) => Err("unexpected single-line edit")),
            on_edit_area?,
          )
      }
    },
  )
}

///|
/// Build an opt-in local-first page. The reducer receives ordinary events.
/// The view also receives the current storage status, so read and write
/// failures can be handled explicitly. Only the selected data is serialized.
/// Use `@core.local_state("draft")` to persist a complete small model or
/// `@core.storage` to keep just one part. Pass `storage_action` to route
/// an existing app event to `Retry` or `ReplaceInvalid`.
pub fn[Model : Eq, Event : FromJson, Data : Eq + FromJson + ToJson] stored_app(
  store : @core.Storage[Model, Data],
  init~ : () -> @core.UpdateResult[Model, Event],
  update~ : (Event, Model) -> @core.UpdateResult[Model, Event],
  view~ : (Model, @core.StorageStatus, @core.Environment) -> UiLayout,
  storage_action~ : (Event) -> @core.StorageAction? = _ => None,
  on_edit? : (String, String) -> Result[Event, String],
  on_edit_area? : (String, String) -> Result[Event, String],
  subscriptions~ : (Model, @core.Environment) -> Array[@core.Sub[Event]] = (
    _,
    _,
  ) => [],
  key~ : String = "main",
  slices~ : Map[String, @core.Slice[Model]] = {},
) -> @core.Core[@core.Stored[Model, Data], @core.StoredEvent[Event]] {
  stored_app_with_selector(
    store,
    init~,
    update~,
    select=(model, status, env) => (model, status, env),
    view=input => view(input.0, input.1, input.2).place_navigation(input.2),
    storage_action~,
    on_edit?,
    on_edit_area?,
    subscriptions~,
    key~,
    slices~,
  )
}

///|
/// Select the inputs for a persisted page separately from the data that
/// goes to storage. The model itself need not implement Eq or any codec.
/// Leaving status out of the selected value skips page rendering on a
/// successful write acknowledgement.
pub fn[Model, Event : FromJson, Data : Eq + FromJson + ToJson, Input : Eq] stored_app_with_selector(
  store : @core.Storage[Model, Data],
  init~ : () -> @core.UpdateResult[Model, Event],
  update~ : (Event, Model) -> @core.UpdateResult[Model, Event],
  select~ : (Model, @core.StorageStatus, @core.Environment) -> Input,
  view~ : (Input) -> UiLayout,
  storage_action~ : (Event) -> @core.StorageAction? = _ => None,
  on_edit? : (String, String) -> Result[Event, String],
  on_edit_area? : (String, String) -> Result[Event, String],
  subscriptions~ : (Model, @core.Environment) -> Array[@core.Sub[Event]] = (
    _,
    _,
  ) => [],
  key~ : String = "main",
  slices~ : Map[String, @core.Slice[Model]] = {},
) -> @core.Core[@core.Stored[Model, Data], @core.StoredEvent[Event]] {
  let app = ui_spec(init~, update~, on_edit?, on_edit_area?, subscriptions~)
  let spec = app.with_storage(store, storage_action~)
  let selectors : Map[String, @core.Slice[@core.Stored[Model, Data]]] = Map([])
  for name, slice in slices {
    selectors[name] = slice.contramap(state => state.model)
  }
  selectors[key] = @core.Slice::select_with_wire(
    (state, env) => select(state.model, state.status, env),
    input => view(input).to_json_value(),
    input => view(input).to_json_string(),
  )
  @core.Core::with_slices(spec, selectors)
}
