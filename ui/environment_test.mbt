///|
test "typed environment selectors update their subtree and subscriptions independently" {
  let show = @core.EnvironmentKey::new(false)
  let size = @core.EnvironmentKey::new(10)
  let mut renders = 0
  let app : @core.Core[String, String] = @ui.app_with_selector(
    init=() => @core.pure(""),
    update=(v, _) => @core.pure(v),
    select=(_, env) => env.get(show),
    view=visible => {
      renders += 1
      @ui.ui_page("page", Literal(if visible { "Visible" } else { "Hidden" }), [])
    },
    subscriptions=(_, env) => {
      if env.get(show) {
        [@core.sub_network("network", _ => None)]
      } else {
        []
      }
    },
    key="page",
  )
  ignore(app.snapshot())
  ignore(app.set_env(app.environment().setting(size, 20)))
  assert_eq(renders, 1)
  let change = app.set_env(app.environment().setting(show, true))
  assert_eq(change.active_subscriptions, 1)
  assert_eq(change.changed_slices, ["page"])
  assert_eq(renders, 2)
  assert_eq(
    app.set_env(app.environment().removing(show)).active_subscriptions,
    0,
  )
  assert_eq(renders, 3)
}
