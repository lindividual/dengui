///|
#derive(ToJson)
pub struct Model {
  count : Int32
  page : Int32
  period : Int32
  compare : Bool
  mask : Int32
  search : String
  sorted : Bool
  menu : Bool
  live : Bool
  tick : Int32
}

///|
#derive(FromJson)
pub enum Event {
  Navigate(Int32)
  Period(Int32)
  Filter(Int32)
  Search(String)
  Compare
  Sort
  Menu
  Reset
  Live
  Tick
}

///|
fn reduce(event : Event, m : Model) -> Model {
  match event {
    Navigate(page) => { ..m, page, menu: false, }
    Period(period) => { ..m, period, }
    Filter(index) => { ..m, mask: m.mask ^ (1 << index), }
    Search(search) => { ..m, search, }
    Compare => { ..m, compare: !m.compare, }
    Sort => { ..m, sorted: !m.sorted, }
    Menu => { ..m, menu: !m.menu, }
    Reset => { ..m, mask: 15, search: "", compare: false, period: 0, }
    Live => { ..m, live: !m.live, tick: 0, }
    Tick if m.live => { ..m, tick: m.tick % 97 + 1, }
    Tick => m
  }
}

///|
fn decode(raw : Json) -> Result[Event, String] {
  let event : Event = match @ui.decode_event(raw) {
    Ok(e) => e
    Err(message) => return Err(message)
  }
  match event {
    Navigate(i) if i < 0 || i >= 9 => Err("unknown page")
    Period(i) if i < 0 || i >= 3 => Err("unknown period")
    Filter(i) if i < 0 || i >= 4 => Err("unknown status")
    Tick => Err("only the active subscription can tick")
    _ => Ok(event)
  }
}

///|
pub fn runtime(
  count : Int32,
  paged~ : Bool = false,
  open_feed~ : Bool = false,
) -> @core.Core[Model, Event] {
  let initial : Model = {
    count: count.clamp(min=1, max=3000),
    page: if open_feed {
      6
    } else {
      0
    },
    period: 0,
    compare: false,
    mask: 15,
    search: "",
    sorted: false,
    menu: false,
    live: false,
    tick: 0,
  }
  let spec : @core.AppSpec[Model, Event] = @core.AppSpec::new(
    init=fn() { @core.pure(initial) },
    update=fn(e, m) { @core.pure(reduce(e, m)) },
    decode_event=decode,
    view_model=fn(m, _) { Json(m) },
    subscriptions=fn(m, _) {
      if m.live {
        [@core.sub_interval("dashboard.live", 100, fn(_) { Some(Tick) })]
      } else {
        []
      }
    },
  )
  let messages = if paged {
    count.clamp(min=1, max=1000000)
  } else {
    initial.count
  }
  let feed_size = fn(m : Model, _ : @core.Environment) {
    if m.page == 6 {
      messages
    } else {
      0
    }
  }
  let feed = if paged {
    @core.Slice::rows(feed_size, count=fn(n) { n }, item=fn(_, i) { message(i) })
  } else {
    @core.Slice::select(feed_size, fn(n) {
      Json::array(Array::makei(n, message))
    })
  }
  @core.Core::with_slices(spec, {
    "catalog": @core.Slice::select(fn(m, _) { m.count }, catalog),
    "rows": @core.Slice::select(
      fn(m, _) { (m.count, m.mask, m.search.to_lower(), m.sorted) },
      visible,
    ),
    "feed": feed,
    "chart": @core.Slice::select(fn(m, _) { (m.period, m.compare) }, chart),
    "metrics": @core.Slice::select(fn(m, _) { m.tick }, metrics),
  })
}
