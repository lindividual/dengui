///|
#export_name("orders")
pub fn orders(count : Int32) -> @gui_bench.Orders {
  @gui_bench.Orders::new(count)
}

///|
#export_name("sortOrders")
pub fn sort_orders(model : @gui_bench.Orders) -> Unit {
  model.toggle_sort()
}

///|
#export_name("rows")
pub fn rows(
  model : @gui_bench.Orders,
  scroll : Double,
  height : Int32,
) -> String {
  model.window(scroll, height).stringify()
}
