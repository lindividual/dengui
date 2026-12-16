///|
test "bench typed navigation transitions and projection validation" (
  b : @bench.T,
) {
  b.bench(name="nav_push_pop_projection", fn() {
    let mut nav : @navigation.Navigation[String, Int32, String] = @navigation.Navigation::new(
      "home", 0,
    ).add_tab("saved", 0)
    for i in 1..<=8 {
      nav = nav.push(i)
    }
    nav = nav.select("saved").push(10).pop().select("home").pop()
    b.keep(nav.projection())
  })
  let mut deep : @navigation.Navigation[String, Int32, String] = @navigation.Navigation::new(
    "home", 0,
  )
  for i in 1..<=15 {
    deep = deep.push(i)
  }
  let proj = deep.projection()
  b.bench(name="nav_projection_validate", fn() { b.keep(proj.valid()) })
}
