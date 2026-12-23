///|
test "phase D host_bind and effect modifiers validate, round-trip DGW2, and simulate headlessly" {
  let parallax = @ui.ui_host_binding(
    Scroll(id="feed", channel="offset_y"),
    @ui.ui_host_interpolate([(0.0, 1.0), (200.0, 0.2)]),
    Opacity,
  )
  let hover_scale = @ui.ui_host_binding(
    Interaction(id="hero", channel="hovered"),
    @ui.ui_host_spring(scale=0.05, offset=1.0, stiffness=320.0, damping=26.0),
    Scale,
  )
  let time_uniform = @ui.ui_host_binding(
    Clock(id="bg", channel="elapsed_sec"),
    @ui.ui_host_clamp(scale=1.0, offset=0.0, min=0.0, max=60.0),
    ShaderUniform("u_time"),
  )
  let tint = @ui.paint(0x146253, dark=0x2dd4bf, opacity=80)
  let hero = @ui.text("hero_title", Literal("Liquid Glass"))
    .bind_host_vars([parallax, hover_scale])
    .effect(
      "liquid_glass",
      uniforms=[
        @ui.ui_uniform_float("u_blur", 12.0),
        @ui.ui_uniform_vec2("u_center", 0.5, 0.5),
        @ui.ui_uniform_color("u_tint", tint),
      ],
      bindings=[time_uniform],
    )
  let sec = @ui.compose("hero_sec", hero)
  let layout = @ui.ui_page("shader_demo", Literal("Shader Demo"), [sec])

  // JSON round-trip
  let wire = layout.to_json_value()
  assert_eq(layout.to_json_string(), wire.stringify())
  let decoded = match @ui.UiScreen::from_json_value(wire) {
    Ok(v) => v
    Err(e) => fail("layout decode failed: " + e)
  }
  assert_eq(decoded.id, "shader_demo")

  // Decode the real DGW2 screen composition BVAL with the frame string table.
  // The core has a binary reader, not a full layout decoder.
  guard wire is { "sections": [{ "composition": expected, .. }], .. } else {
    fail("missing wire composition")
  }
  let st = @core.Dgw2StringTable::new()
  let bin = layout.encode_dgw2_screen(st)
  guard @core.decode_dgw2_string_table(st.encode()) is Ok(strings) else {
    fail("DGW2 string table decode failed")
  }
  let rd = @core.Dgw2Reader::new(bin)
  assert_eq(rd.read_str_ref(strings), Ok("shader_demo"))
  assert_eq(rd.read_u8(), Ok(b'\x00'))
  assert_eq(rd.read_str_ref(strings), Ok("Shader Demo"))
  assert_eq(rd.read_u8(), Ok(b'\x00'))
  assert_true(rd.read_u16_le() is Ok(_))
  assert_eq(rd.read_uvarint(), Ok(1))
  assert_eq(rd.read_str_ref(strings), Ok("hero_sec"))
  assert_eq(rd.read_u8(), Ok(b'\x10'))
  assert_eq(rd.read_bval(strings), Ok(expected))

  // Passive slot allows visual host_bind & effect modifiers
  let passive_ok = @ui.ui_slot(
    @ui.column([@ui.text("lbl", Literal("Badge"))])
    .bind_host_var(hover_scale)
    .effect("glow", uniforms=[@ui.ui_uniform_float("intensity", 0.8)]),
  )
  assert_true(passive_ok is Some(_))

  // Headless UiSession inspect + simulate_host_var
  let session = @ui.UiSession::new()
  assert_eq(session.present_layout(layout), Ok(()))
  let inspected = session.inspect_ui()
  guard inspected is { "effects": Array(effects), .. } else {
    fail("expected effects in inspect_ui")
  }
  assert_eq(effects.length(), 1)
  guard effects[0]
    is {
      "id": "liquid_glass",
      "bindings_count": 1.0,
      "uniforms": Array(uniforms),
      ..
    } else {
    fail("missing effect metadata")
  }
  assert_eq(uniforms.length(), 3)
  assert_true(
    uniforms[0] is { "kind": "float", "name": "u_blur", "value": 12.0, .. },
  )
  assert_true(
    uniforms[1]
    is { "kind": "vec2", "name": "u_center", "x": 0.5, "y": 0.5, .. },
  )
  assert_true(
    uniforms[2] is { "kind": "color", "name": "u_tint", "paint": Object(_), .. },
  )
  let decoded_session = @ui.UiSession::new()
  assert_eq(decoded_session.present_json(wire), Ok(()))
  assert_eq(decoded_session.inspect_ui(), inspected)

  let sim = session.command({
    "cmd": "simulate_host_var",
    "vars": {
      "scroll:feed:offset_y": 100.0,
      "interaction:hero:hovered": 1.0,
      "clock:bg:elapsed_sec": 2.5,
    },
  })
  guard sim is { "ok": true, "targets": Array(targets), .. } else {
    fail("expected simulate_host_var targets")
  }
  assert_eq(targets.length(), 3)
  assert_true(
    targets[0]
    is {
      "source": "scroll:feed:offset_y",
      "target": "opacity",
      "value": 0.6,
      ..
    },
  )
  assert_true(
    targets[1]
    is {
      "source": "interaction:hero:hovered",
      "target": "scale",
      "value": 1.05,
      ..
    },
  )
  assert_true(
    targets[2]
    is {
      "source": "clock:bg:elapsed_sec",
      "target": "uniform:u_time",
      "value": 2.5,
      "effect_id": "liquid_glass",
      ..
    },
  )

  assert_eq(session.inspect_ui(), inspected)

  // Pure expression evaluation edge checks
  assert_eq(
    @ui.ui_host_clamp(scale=2.0, offset=1.0, min=0.0, max=5.0).eval(10.0),
    5.0,
  )
  assert_eq(
    @ui.ui_host_interpolate([(0.0, 10.0), (10.0, 20.0)]).eval(-5.0),
    10.0,
  )
  assert_eq(
    @ui.ui_host_interpolate([(0.0, 10.0), (10.0, 20.0)]).eval(15.0),
    20.0,
  )
}
