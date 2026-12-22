///|
/// Paging and refresh dispatch plain application events. Sheet operations and
/// confirmations belong to the controls in the page.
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
/// A bounded horizontal viewport. Each page has its own subtree. Update
/// selected in your reducer when the user settles on a different page.
///
/// ```mbt check
/// test {
///   let pages = [@ui.text("a", Literal("A")), @ui.text("b", Literal("B"))]
///   ignore(
///     @ui.pager("gallery", pages, selected=0, on_change=i => @ui.ui_event(i)),
///   )
/// }
/// ```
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
/// Refresh a vertically scrolling subtree independently of page refresh.
/// Set refreshing while the request is in flight.
///
/// ```mbt check
/// test {
///   let feed = @ui.text("title", Literal("News"))
///   ignore(@ui.refresh_container("feed", feed, on_refresh=@ui.ui_event("load")))
/// }
/// ```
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
