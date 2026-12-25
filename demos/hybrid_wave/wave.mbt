///|
#derive(Eq, Debug, FromJson, ToJson)
pub(all) enum WaveKind {
  Sine
  Square
  Sawtooth
}

///|
#derive(Eq)
pub struct Model {
  freq : Double
  amp : Double
  phase : Double
  kind : WaveKind
  playing : Bool
  toast_seq : Int32
  toast_msg : String?
}

///|
#derive(Eq)
priv struct MainInput {
  freq : Double
  amp : Double
  kind : WaveKind
  playing : Bool
  toast_seq : Int32
  toast_msg : String?
}

///|
#derive(Eq)
priv struct WaveKey {
  freq : Double
  amp : Double
  phase : Double
  kind : WaveKind
  playing : Bool
}

///|
#derive(FromJson, ToJson)
pub(all) enum Event {
  SetFreq(Double)
  SetAmp(Double)
  SetPhase(Double)
  SetKind(WaveKind)
  TogglePlay
  ResetPhase
  Tick
  DismissToast
}

///|
fn kind_wire(k : WaveKind) -> String {
  match k {
    Sine => "sine"
    Square => "square"
    Sawtooth => "sawtooth"
  }
}

///|
fn kind_label(k : WaveKind) -> String {
  match k {
    Sine => "Sine"
    Square => "Square"
    Sawtooth => "Sawtooth"
  }
}

///|
pub fn initial_model() -> Model {
  {
    freq: 2.5,
    amp: 80.0,
    phase: 0.0,
    kind: Sine,
    playing: false,
    toast_seq: 0,
    toast_msg: None,
  }
}

///|
fn wrap_phase(p : Double) -> Double {
  let tau = 2.0 * @math.PI
  let mut v = p
  while v < 0.0 {
    v += tau
  }
  while v >= tau {
    v -= tau
  }
  v
}

///|
pub fn reduce(ev : Event, m : Model) -> Model {
  match ev {
    SetFreq(f) => { ..m, freq: f.clamp(min=1.0, max=12.0), }
    SetAmp(a) => { ..m, amp: a.clamp(min=10.0, max=100.0), }
    SetPhase(p) => { ..m, phase: wrap_phase(p), }
    SetKind(k) => { ..m, kind: k, }
    TogglePlay => { ..m, playing: !m.playing, }
    ResetPhase =>
      {
        ..m,
        phase: 0.0,
        playing: false,
        toast_seq: m.toast_seq + 1,
        toast_msg: Some("Phase reset to 0.00 rad"),
      }
    Tick =>
      if m.playing {
        { ..m, phase: wrap_phase(m.phase + 0.16), }
      } else {
        m
      }
    DismissToast => { ..m, toast_msg: None, }
  }
}

///|
fn sample_wave(
  freq : Double,
  amp_pct : Double,
  phase : Double,
  kind : WaveKind,
  count~ : Int32 = 64,
) -> Array[Double] {
  let a = amp_pct / 100.0
  let tau = 2.0 * @math.PI
  let samples : Array[Double] = []
  for i in 0..<count {
    let t = i.to_double() / (count - 1).to_double()
    let angle = t * freq * tau + phase
    let raw = match kind {
      Sine => @math.sin(angle)
      Square => if @math.sin(angle) >= 0.0 { 1.0 } else { -1.0 }
      Sawtooth => {
        let cycles = angle / tau
        let frac = cycles - cycles.floor()
        2.0 * frac - 1.0
      }
    }
    samples.push(raw * a)
  }
  samples
}

///|
fn wave_slice_json(key : WaveKey) -> Json {
  let samples = sample_wave(key.freq, key.amp, key.phase, key.kind)
  Json::object({
    "freq": Json(key.freq),
    "amp": Json(key.amp),
    "phase": Json(key.phase),
    "kind": Json(kind_wire(key.kind)),
    "playing": Json(key.playing),
    "samples": Json::array(samples.map(v => Json::number(v))),
  })
}

///|
fn main_layout(input : MainInput) -> @ui.UiLayout {
  let amp_pct = input.amp.round().to_int()
  let hero_grad = @ui.linear_gradient(
    [
      @ui.gradient_stop(0, @ui.paint(0xe0f2fe, dark=0x0f293a, opacity=95)),
      @ui.gradient_stop(100, @ui.paint(0xf0fdfa, dark=0x111827, opacity=95)),
    ],
    angle=135,
  )
  let scope_card = @ui.column(
      [
        @ui.text(
          "scope-title",
          Literal(
            "\{kind_label(input.kind)} · \{input.freq} Hz · \{amp_pct}%",
          ),
          size=15,
          weight=600,
        ),
        @ui.custom_slot(
          "oscilloscope",
          "wave",
          Literal(
            "Oscilloscope Canvas (drag horizontally in host to scrub phase)",
          ),
          ratio=2.1,
        ),
      ],
      gap=10,
    )
    .padding(x=14, y=14)
    .radius(16)
    .elevation(1)
    .background_gradient(hero_grad)

  let controls = @ui.ui_section(
    "wave-controls",
    [
      @ui.ui_row(
        "wave-summary",
        Literal("CustomSlot Status"),
        subtitle=Literal("Phase scrubbing updates only slice \"wave\""),
        value=Literal("\{kind_label(input.kind)} (\{amp_pct}%)"),
        icon=Sparkles,
      ),
      @ui.slider(
        "freq",
        Literal("Frequency (Hz)"),
        input.freq,
        min=1.0,
        max=12.0,
        step=0.5,
        label=Literal("\{input.freq} Hz"),
      ),
      @ui.slider(
        "amp",
        Literal("Amplitude"),
        input.amp,
        min=10.0,
        max=100.0,
        step=1.0,
        label=Literal("\{amp_pct}%"),
      ),
      Picker(
        id="kind",
        title=Literal("Waveform"),
        style=Segmented,
        selected=kind_wire(input.kind),
        options=[
          {
            value: "sine",
            label: Literal("Sine"),
            action: @ui.ui_event(SetKind(Sine)),
          },
          {
            value: "square",
            label: Literal("Square"),
            action: @ui.ui_event(SetKind(Square)),
          },
          {
            value: "sawtooth",
            label: Literal("Sawtooth"),
            action: @ui.ui_event(SetKind(Sawtooth)),
          },
        ],
      ),
      Toggle(
        id="play",
        title=Literal("Auto Sweep Phase"),
        subtitle=Some(Literal("33 ms core interval drives native CustomSlot")),
        checked=input.playing,
        action=@ui.ui_event(TogglePlay),
      ),
      Button(
        @ui.ui_button(
          "reset-phase",
          Literal("Reset Phase (⌘R / Ctrl+R)"),
          @ui.ui_event(ResetPhase),
          role=Secondary,
          icon=Some(Refresh),
        ),
      ),
    ],
    header=Some(Literal("Semantic Controls")),
  )

  let toast = input.toast_msg.map(msg => {
    @ui.ui_toast(
      "wave-toast-\{input.toast_seq}",
      Literal(msg),
      tone=Positive,
      duration_ms=2400,
      on_dismiss=@ui.ui_event(DismissToast),
    )
  })

  @ui.ui_page(
    "hybrid-wave",
    Literal("Hybrid Wave"),
    [@ui.stack([@ui.composed_section("scope-card", scope_card), controls])],
    toast?,
    shortcuts=[
      @ui.ui_shortcut(
        "sc-reset",
        "r",
        @ui.ui_event(ResetPhase),
        modifiers=[Primary],
        label=Literal("Reset Phase"),
        allow_in_input=true,
      ),
    ],
  )
}

///|
pub fn runtime() -> @core.Core[Model, Event] {
  let wave_slice : @core.Slice[Model] = @core.Slice::select(
    (m, _) => {
      freq: m.freq,
      amp: m.amp,
      phase: m.phase,
      kind: m.kind,
      playing: m.playing,
    },
    wave_slice_json,
  )
  @ui.app_with_selector(
    init=() => @core.pure(initial_model()),
    update=(ev, m) => @core.pure(reduce(ev, m)),
    select=(m, _) => {
      freq: m.freq,
      amp: m.amp,
      kind: m.kind,
      playing: m.playing,
      toast_seq: m.toast_seq,
      toast_msg: m.toast_msg,
    },
    view=main_layout,
    on_input=(id, input) => {
      match (id, input) {
        ("freq", Number(v)) => Ok(SetFreq(v))
        ("amp", Number(v)) => Ok(SetAmp(v))
        _ => Err("unknown control: " + id)
      }
    },
    subscriptions=(m, _) => {
      if m.playing {
        [@core.sub_interval("wave-tick", 33, _ => Some(Tick))]
      } else {
        []
      }
    },
    slices={ "wave": wave_slice },
  )
}
