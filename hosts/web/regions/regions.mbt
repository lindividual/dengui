///|
/// Detached browser data for locally authored, literal command regions.
#external
pub type RegionScreen

///|
extern "js" fn create(id : String, slots : FixedArray[String]) -> RegionScreen =
  #|(id,slots) => ({id, slots, sections: []})

///|
extern "js" fn section(screen : RegionScreen, id : String) -> Unit =
  #|(s,id) => { s.sections.push({id, items:[]}) }

///|
extern "js" fn button(
  screen : RegionScreen,
  id : String,
  text : String,
  disabled : Bool,
) -> Unit =
  #|(s,id,text,disabled) => {
  #|  s.sections.at(-1).items.push({kind:"button", button:{
  #|    id, label:{kind:"literal",text}, disabled:!!disabled,
  #|    action:{event_json:{event:id},confirm:null,open_sheet:null,dismiss_sheet:false}
  #|  }})
  #|}

///|
/// Compile a local command screen without linking the full wire codec.
/// Reject unsupported controls and actions rather than dropping confirmation.
pub fn project(
  screen : @ui.UiScreen,
  slots~ : Array[String] = [],
) -> RegionScreen? {
  guard screen.sheets.is_empty() else { return None }
  let result = create(
    screen.id,
    FixedArray::makei(slots.length(), i => slots[i]),
  )
  for group in screen.sections {
    section(result, group.id)
    for item in group.items {
      guard item is Button(b) &&
        b.label is Literal(label) &&
        b.action.confirm is None &&
        b.action.open_sheet is None &&
        !b.action.dismiss_sheet &&
        b.action.event_json is Some({ "event": String(event), .. }) &&
        event == b.id else {
        return None
      }
      button(result, b.id, label, b.disabled)
    }
  }
  Some(result)
}
