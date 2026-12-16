///|
#derive(ToJson)
priv struct ChartPoint {
  day : Double
  a : Double
  b : Double
}

///|
test "bench monotone 2-series chart construction and wire encoding" (
  b : @bench.T,
) {
  let rows = Array::makei(256, i => {
    day: i.to_double(),
    a: (i * 17 % 100).to_double() + 10.0,
    b: (i * 31 % 80).to_double() + 5.0,
  })
  fn build() -> @ui.UiItem {
    @ui.chart(
      "perf",
      Literal("Performance"),
      Literal("256 samples"),
      rows,
      x=r => r.day,
      series=[
        @ui.Series(r => r.a, name="A", curve=Monotone),
        @ui.Series(r => r.b, name="B", curve=Monotone, dashed=true),
      ],
      axes=true,
      grid=true,
      legend=Bottom,
      tooltip=true,
      zoom=true,
    ).unwrap()
  }
  b.bench(name="chart_monotone_256_2series", fn() { b.keep(build()) })
  b.bench(name="chart_monotone_wire_256", fn() {
    b.keep(build().to_json_value().stringify())
  })
}
