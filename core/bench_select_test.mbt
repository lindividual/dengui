///|
test "bench small updates with many selected slices" (b : @bench.T) {
  let spec : @core.AppSpec[Int32, Bool] = @core.AppSpec::new(
    init=() => @core.pure(0),
    update=(change, n) => @core.pure(if change { n + 1 } else { n }),
    view_model=(_, _) => Json::null(),
    decode_event=_ => Err("typed only"),
  )
  for count in [1, 32, 256] {
    let slices : Map[String, @core.Slice[Int32]] = Map([])
    for i in 0..<count {
      let offset = i
      slices["card-\{i}"] = @core.Slice::select(
        (n, _) => (n + offset) / count,
        value => Json(value),
      )
    }
    let core = @core.Core::with_slices(spec, slices)
    guard core.snapshot().changed_slices.length() == count else {
      abort("missing slices")
    }
    for change in [false, true] {
      let expected = if change { 1 } else { 0 }
      b.bench(name="selected_\{count}_changed_\{expected}", () => {
        let step = core.dispatch(change)
        guard step.changed_slices.length() == expected else {
          abort("bad delta")
        }
        b.keep(step)
      })
    }
  }
}
