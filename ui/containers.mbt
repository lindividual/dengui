///|
#derive(Eq, Debug, ToJson, FromJson)
priv struct PagerSpec {
  id : String
  selected : Int32
  actions : Array[Json]
}

///|
#derive(Eq, Debug, ToJson, FromJson)
priv struct ContainerRefreshSpec {
  id : String
  refreshing : Bool
  action : Json
}

///|
fn container_action_valid(raw : Json) -> Bool {
  UiAction::from_json_value(raw)
  is Ok(
    {
      event_json: Some(Object(_)),
      confirm: None,
      open_sheet: None,
      dismiss_sheet: false,
    },
  )
}

///|
pub fn pager(
  id : String,
  pages : Array[UiNode],
  selected~ : Int32,
  on_change~ : (Int32) -> UiAction,
  height~ : Int32 = 320,
) -> UiNode {
  let root = node("pager", children=pages).height(height)
  let pager : PagerSpec = {
    id,
    selected,
    actions: Array::makei(pages.length(), i => on_change(i).to_json_value()),
  }
  { ..root, spec: { ..root.spec, pager: Some(pager), }, }
}

///|
pub fn refresh_container(
  id : String,
  child : UiNode,
  on_refresh~ : UiAction,
  refreshing~ : Bool = false,
  height~ : Int32 = 320,
) -> UiNode {
  let root = node("refresh", children=[child]).height(height)
  let refresh : ContainerRefreshSpec = {
    id,
    refreshing,
    action: on_refresh.to_json_value(),
  }
  { ..root, spec: { ..root.spec, refresh: Some(refresh), }, }
}
