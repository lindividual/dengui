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

  // Decode the native DGW2 screen composition node with the frame string table.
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
  // Native UiNode: kind=text (0x08), align=stretch (0x03), flags=slot(1)|typography(64)|modifiers(16384)
  assert_eq(rd.read_u8(), Ok(b'\x08'))
  assert_eq(rd.read_u8(), Ok(b'\x03'))
  assert_eq(rd.read_u16_le(), Ok(16449))
  assert_eq(rd.read_uvarint(), Ok(0)) // slot
  assert_eq(rd.read_uvarint(), Ok(16)) // size
  assert_eq(rd.read_uvarint(), Ok(400)) // weight
  assert_eq(rd.read_f64_le(), Ok(1.5)) // line_height
  assert_eq(rd.read_f64_le(), Ok(0.0)) // tracking
  assert_eq(rd.read_u8(), Ok(b'\x00')) // heading
  assert_eq(rd.read_u8(), Ok(b'\x00')) // typography color/gradient flags
  // 2 modifiers: host_bind (0x18), effect (0x19)
  assert_eq(rd.read_uvarint(), Ok(2))
  assert_eq(rd.read_u8(), Ok(b'\x18'))
  assert_eq(rd.read_uvarint(), Ok(2))
  // binding 0: scroll/feed/offset_y -> interpolate -> opacity
  assert_eq(rd.read_u8(), Ok(b'\x01'))
  assert_eq(rd.read_str_ref(strings), Ok("feed"))
  assert_eq(rd.read_str_ref(strings), Ok("offset_y"))
  assert_eq(rd.read_u8(), Ok(b'\x01'))
  assert_eq(rd.read_uvarint(), Ok(2))
  assert_eq(rd.read_f64_le(), Ok(0.0))
  assert_eq(rd.read_f64_le(), Ok(1.0))
  assert_eq(rd.read_f64_le(), Ok(200.0))
  assert_eq(rd.read_f64_le(), Ok(0.2))
  assert_eq(rd.read_str_ref(strings), Ok("opacity"))
  // binding 1: interaction/hero/hovered -> spring -> scale
  assert_eq(rd.read_u8(), Ok(b'\x03'))
  assert_eq(rd.read_str_ref(strings), Ok("hero"))
  assert_eq(rd.read_str_ref(strings), Ok("hovered"))
  assert_eq(rd.read_u8(), Ok(b'\x02'))
  assert_eq(rd.read_u8(), Ok(b'\x0F'))
  assert_eq(rd.read_f64_le(), Ok(0.05))
  assert_eq(rd.read_f64_le(), Ok(1.0))
  assert_eq(rd.read_f64_le(), Ok(320.0))
  assert_eq(rd.read_f64_le(), Ok(26.0))
  assert_eq(rd.read_str_ref(strings), Ok("scale"))
  // modifier 1: effect liquid_glass
  assert_eq(rd.read_u8(), Ok(b'\x19'))
  assert_eq(rd.read_str_ref(strings), Ok("liquid_glass"))
  assert_eq(rd.read_uvarint(), Ok(3))
  assert_eq(rd.read_str_ref(strings), Ok("u_blur"))
  assert_eq(rd.read_u8(), Ok(b'\x00'))
  assert_eq(rd.read_f64_le(), Ok(12.0))
  assert_eq(rd.read_str_ref(strings), Ok("u_center"))
  assert_eq(rd.read_u8(), Ok(b'\x01'))
  assert_eq(rd.read_f64_le(), Ok(0.5))
  assert_eq(rd.read_f64_le(), Ok(0.5))
  assert_eq(rd.read_str_ref(strings), Ok("u_tint"))
  assert_eq(rd.read_u8(), Ok(b'\x02'))
  assert_eq(rd.read_i32_le(), Ok(0x146253))
  assert_eq(rd.read_i32_le(), Ok(0x2dd4bf))
  assert_eq(rd.read_u8(), Ok((80).to_byte()))
  assert_eq(rd.read_uvarint(), Ok(1))
  assert_eq(rd.read_u8(), Ok(b'\x04'))
  assert_eq(rd.read_str_ref(strings), Ok("bg"))
  assert_eq(rd.read_str_ref(strings), Ok("elapsed_sec"))
  assert_eq(rd.read_u8(), Ok(b'\x00'))
  assert_eq(rd.read_u8(), Ok(b'\x0F'))
  assert_eq(rd.read_f64_le(), Ok(1.0))
  assert_eq(rd.read_f64_le(), Ok(0.0))
  assert_eq(rd.read_f64_le(), Ok(0.0))
  assert_eq(rd.read_f64_le(), Ok(60.0))
  assert_eq(rd.read_str_ref(strings), Ok("uniform:u_time"))
  // section item count == 1 (the hero text row)
  assert_eq(rd.read_uvarint(), Ok(1))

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
