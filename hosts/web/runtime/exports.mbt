///|
#external
pub type Exports

///|
extern "js" fn exports(
  create_session : () -> @ui.UiSession,
  clear_screen : (@ui.UiSession) -> Unit,
  present_screen : (@ui.UiSession, String) -> String,
  ui_command : (@ui.UiSession, String) -> String,
  ui_row_command : (@ui.UiSession, String, String) -> String,
  ui_rows_command : (
    @ui.UiSession,
    String,
    (String, Int32, Int32, Int32) -> String,
  ) -> String,
  new_index : (Int32, Double) -> @ui.MeasuredRows,
  measure : (@ui.MeasuredRows, Int32, Double) -> Bool,
  anchor : (@ui.MeasuredRows, Double, Double, Double, Double) -> @ui.RowAnchor,
  anchor_at : (Int32) -> @ui.RowAnchor,
  restore : (@ui.MeasuredRows, @ui.RowAnchor, Double, Double) -> Double,
  window_for : (@ui.MeasuredRows, Double, Double, Int32, Double) -> String,
  read_rows : (String, Int32, Int32, Int32) -> BrowserValue,
) -> Exports =
  #|(createSession, clearScreen, presentScreen, uiCommand, uiRowCommand, uiRowsCommand,
  #| newIndex, measure, anchor, anchorAt, restore, windowFor, readRows) => Object.freeze({
  #|  createSession, clearScreen, presentScreen, uiCommand, uiRowCommand, uiRowsCommand,
  #|  newIndex, measure, anchor, anchorAt, restore, windowFor, readRows
  #|})

///|
pub fn web_host() -> Exports {
  exports(
    @semantic.create_session, @semantic.clear_screen, @semantic.present_screen, @semantic.ui_command,
    @semantic.ui_row_command, @semantic.ui_rows_command, @measured.new_index, @measured.measure,
    @measured.anchor, @measured.anchor_at, @measured.restore, @measured.window_for,
    read_rows,
  )
}
