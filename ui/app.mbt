///|
pub fn[Model : Eq, Event : FromJson] app(
  init~ : () -> @core.UpdateResult[Model, Event],
  update~ : (Event, Model) -> @core.UpdateResult[Model, Event],
  view~ : (Model, @core.Environment) -> UiLayout,
  on_input? : (String, UiInput) -> Result[Event, String],
  on_gesture? : (UiGestureEvent) -> Result[Event, String],
  subscriptions~ : (Model, @core.Environment) -> Array[@core.Sub[Event]] = (
    _,
    _,
  ) => [],
  key~ : String = "main",
  slices~ : Map[String, @core.Slice[Model]] = {},
  theme? : UiTheme,
) -> @core.Core[Model, Event] {
  app_with_selector(
    init~,
    update~,
    select=(model, env) => (model, env),
    view=input => view(input.0, input.1).place_navigation(input.1),
    on_input?,
    on_gesture?,
    subscriptions~,
    key~,
    slices~,
    theme?,
  )
}

///|
pub fn[Model, Event : FromJson, Input : Eq] app_with_selector(
  init~ : () -> @core.UpdateResult[Model, Event],
  update~ : (Event, Model) -> @core.UpdateResult[Model, Event],
  select~ : (Model, @core.Environment) -> Input,
  view~ : (Input) -> UiLayout,
  on_input? : (String, UiInput) -> Result[Event, String],
  on_gesture? : (UiGestureEvent) -> Result[Event, String],
  subscriptions~ : (Model, @core.Environment) -> Array[@core.Sub[Event]] = (
    _,
    _,
  ) => [],
  key~ : String = "main",
  slices~ : Map[String, @core.Slice[Model]] = {},
  theme? : UiTheme,
) -> @core.Core[Model, Event] {
  let spec = ui_spec(init~, update~, on_input?, on_gesture?, subscriptions~)
  let selectors = slices.copy()
  selectors[key] = @core.Slice::select_with_patch_dgw2(
    select,
    themed_view(view, theme),
    layout => layout.to_json_value(),
    layout => layout.to_json_string(),
    diff_layout_patch,
    (layout, st) => layout.encode_dgw2_screen(st),
    (prev, next, st) => UiLayout::diff_dgw2_patch(prev, next, st),
  )
  @core.Core::with_slices(spec, selectors)
}

///|
fn[Input] themed_view(
  view : (Input) -> UiLayout,
  theme : UiTheme?,
) -> (Input) -> UiLayout {
  match theme {
    None => view
    Some(t) => input => view(input).with_theme(t)
  }
}

///|
fn[Model, Event : FromJson] ui_spec(
  init~ : () -> @core.UpdateResult[Model, Event],
  update~ : (Event, Model) -> @core.UpdateResult[Model, Event],
  on_input? : (String, UiInput) -> Result[Event, String],
  on_gesture? : (UiGestureEvent) -> Result[Event, String],
  subscriptions~ : (Model, @core.Environment) -> Array[@core.Sub[Event]],
) -> @core.AppSpec[Model, Event] {
  @core.AppSpec::new(
    init~,
    update~,
    subscriptions~,
    view_model=(_, _) => Json::object({}),
    decode_event=input => {
      if input is { "gesture": _, .. } {
        guard on_gesture is Some(handler) else {
          return Err("no gesture handler")
        }
        return match decode_gesture(input) {
          Ok(event) => handler(event)
          Err(message) => Err(message)
        }
      }
      match on_input {
        None => decode_event(input)
        Some(handler) => decode_input_event(input, handler)
      }
    },
  )
}

///|
pub fn[Model : Eq, Event : FromJson, Data : Eq + FromJson + ToJson] stored_app(
  store : @core.Storage[Model, Data],
  init~ : () -> @core.UpdateResult[Model, Event],
  update~ : (Event, Model) -> @core.UpdateResult[Model, Event],
  view~ : (Model, @core.StorageStatus, @core.Environment) -> UiLayout,
  storage_action~ : (Event) -> @core.StorageAction? = _ => None,
  on_input? : (String, UiInput) -> Result[Event, String],
  on_gesture? : (UiGestureEvent) -> Result[Event, String],
  subscriptions~ : (Model, @core.Environment) -> Array[@core.Sub[Event]] = (
    _,
    _,
  ) => [],
  key~ : String = "main",
  slices~ : Map[String, @core.Slice[Model]] = {},
  theme? : UiTheme,
) -> @core.Core[@core.Stored[Model, Data], @core.StoredEvent[Event]] {
  stored_app_with_selector(
    store,
    init~,
    update~,
    select=(model, status, env) => (model, status, env),
    view=input => view(input.0, input.1, input.2).place_navigation(input.2),
    storage_action~,
    on_input?,
    on_gesture?,
    subscriptions~,
    key~,
    slices~,
    theme?,
  )
}

///|
pub fn[Model, Event : FromJson, Data : Eq + FromJson + ToJson, Input : Eq] stored_app_with_selector(
  store : @core.Storage[Model, Data],
  init~ : () -> @core.UpdateResult[Model, Event],
  update~ : (Event, Model) -> @core.UpdateResult[Model, Event],
  select~ : (Model, @core.StorageStatus, @core.Environment) -> Input,
  view~ : (Input) -> UiLayout,
  storage_action~ : (Event) -> @core.StorageAction? = _ => None,
  on_input? : (String, UiInput) -> Result[Event, String],
  on_gesture? : (UiGestureEvent) -> Result[Event, String],
  subscriptions~ : (Model, @core.Environment) -> Array[@core.Sub[Event]] = (
    _,
    _,
  ) => [],
  key~ : String = "main",
  slices~ : Map[String, @core.Slice[Model]] = {},
  theme? : UiTheme,
) -> @core.Core[@core.Stored[Model, Data], @core.StoredEvent[Event]] {
  let app = ui_spec(init~, update~, on_input?, on_gesture?, subscriptions~)
  let spec = app.with_storage(store, storage_action~)
  let selectors : Map[String, @core.Slice[@core.Stored[Model, Data]]] = Map([])
  for name, slice in slices {
    selectors[name] = slice.contramap(state => state.model)
  }
  selectors[key] = @core.Slice::select_with_patch_dgw2(
    (state, env) => select(state.model, state.status, env),
    themed_view(view, theme),
    layout => layout.to_json_value(),
    layout => layout.to_json_string(),
    diff_layout_patch,
    (layout, st) => layout.encode_dgw2_screen(st),
    (prev, next, st) => UiLayout::diff_dgw2_patch(prev, next, st),
  )
  @core.Core::with_slices(spec, selectors)
}
