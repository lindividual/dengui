///|
fn forms_page(
  email : String,
  email_error : @ui.UiText?,
  password : String,
  country : String?,
  countries~ : Array[@ui.UiChoice] = forms_countries(),
) -> @ui.UiLayout {
  @ui.ui_page("signup", Literal("Sign up"), [
    @ui.stack([
      @ui.ui_section("account", [
        @ui.text_field(
          "email",
          Literal("Email"),
          email,
          placeholder=Literal("you@example.com"),
          keyboard=Email,
          submit_label=Next,
          on_submit=@ui.ui_dispatch({ "event": "FocusPassword" }),
          error?=email_error,
        ),
        @ui.text_field(
          "password",
          Literal("Password"),
          password,
          secure=true,
          submit_label=Go,
          on_submit=@ui.ui_dispatch({ "event": "Submit" }),
        ),
        @ui.search_picker(
          "country",
          Literal("Country"),
          countries,
          selected?=country,
          placeholder=Literal("Search countries"),
          clearable=true,
        ),
      ]),
    ]),
  ])
}

///|
fn forms_countries() -> Array[@ui.UiChoice] {
  [
    @ui.choice("cn", Literal("China"), detail=Literal("+86")),
    @ui.choice("fr", Literal("France"), detail=Literal("+33")),
    @ui.choice("jp", Literal("Japan"), detail=Literal("+81"), icon=Globe),
  ]
}

///|
test "default text fields keep the v1 wire shape" {
  let item = @ui.text_field("q", Literal("Query"), "a")
  let wire = @ui.ui_screen("s", Literal("S"), [@ui.ui_section("m", [item])]).to_json_string()
  assert_true(
    wire.contains(
      "{\"kind\":\"text_field\",\"id\":\"q\",\"title\":{\"kind\":\"literal\",\"text\":\"Query\"},\"value\":\"a\",\"placeholder\":null,\"disabled\":false}",
    ),
    msg=wire,
  )
  let area = @ui.text_area("n", Literal("Notes"), "x")
  assert_true(!area.to_json_value().stringify().contains("\"error\""))
}

///|
test "form fields and search picker round trip with wire parity" {
  let page = forms_page(
    "bad",
    Some(Literal("Enter a valid email")),
    "pw",
    Some("fr"),
  )
  assert_eq(page.to_json_string(), page.to_json_value().stringify())
  let wire = page.to_json_string()
  assert_true(wire.contains("\"keyboard\":\"email\""), msg=wire)
  assert_true(wire.contains("\"submit_label\":\"next\""), msg=wire)
  assert_true(wire.contains("\"secure\":true"), msg=wire)
  assert_true(
    wire.contains(
      "\"error\":{\"kind\":\"literal\",\"text\":\"Enter a valid email\"}",
    ),
    msg=wire,
  )
  assert_true(
    wire.contains(
      "{\"value\":\"jp\",\"label\":{\"kind\":\"literal\",\"text\":\"Japan\"},\"detail\":{\"kind\":\"literal\",\"text\":\"+81\"},\"icon\":\"globe\"}",
    ),
    msg=wire,
  )
  assert_true(
    wire.contains(
      "{\"value\":\"cn\",\"label\":{\"kind\":\"literal\",\"text\":\"China\"},\"detail\":{\"kind\":\"literal\",\"text\":\"+86\"}}",
    ),
    msg=wire,
  )
  for item in page.screen.sections[0].items {
    assert_eq(@ui.UiItem::from_json_value(item.to_json_value()), Ok(item))
  }
  let session = @ui.UiSession::new()
  assert_eq(session.present_json(page.to_json_value()), Ok(()))
}

///|
test "session exposes submit targets, hides secure values, and validates choices" {
  let session = @ui.UiSession::new()
  assert_eq(
    session.present_layout(forms_page("a@b.co", None, "hunter2", None)),
    Ok(()),
  )
  let inspected = session.inspect_ui()
  assert_true(
    inspected
    is {
      "controls": [
        { "id": "email", "role": "text_field", .. },
        { "id": "email.$submit", "role": "submit", .. },
        { "id": "password", "role": "text_field", .. },
        { "id": "password.$submit", "role": "submit", .. },
        { "id": "country", "role": "search_picker", .. },
      ],
      ..
    },
    msg=inspected.stringify(),
  )
  let secret = session.command({ "cmd": "control", "id": "password" })
  assert_true(secret is { "secure": true, .. }, msg=secret.stringify())
  assert_true(!secret.stringify().contains("hunter2"))
  assert_true(
    session.command({ "cmd": "control", "id": "email" })
    is { "value": "a@b.co", .. },
  )
  assert_true(
    session.command({ "cmd": "activate", "rev": 1, "id": "email.$submit" })
    is { "event_json": { "event": "FocusPassword", .. }, "rev": 2, .. },
  )
  let picked = session.command({
    "cmd": "edit",
    "rev": 2,
    "id": "country",
    "value": "jp",
  })
  assert_true(
    picked
    is {
      "event_json": {
        "$dengui_input": {
          "id": "country",
          "kind": "choice",
          "value": "jp",
          ..
        },
        ..
      },
      ..
    },
    msg=picked.stringify(),
  )
  assert_true(
    session.command({ "cmd": "edit", "rev": 3, "id": "country", "value": "xx" })
    is { "ok": false, .. },
  )
  assert_true(
    session.command({ "cmd": "edit", "rev": 3, "id": "country", "value": "" })
    is { "event_json": { "$dengui_input": { "value": "", .. }, .. }, .. },
  )
  let decoded : Result[String, String] = @ui.decode_input_event(
    { "$dengui_input": { "id": "country", "kind": "choice", "value": "fr" } },
    (id, input) => {
      match (id, input) {
        ("country", Text(v)) => Ok(v)
        _ => Err("unexpected")
      }
    },
  )
  assert_eq(decoded, Ok("fr"))
}

///|
test "value, error and selection changes ship as $values slots" {
  let before = forms_page("a", None, "", Some("cn"))
  let typed = forms_page("ab", Some(Literal("Missing @")), "", Some("jp"))
  guard before.diff_values_patch(typed) is Some((patch, wire)) else {
    fail("expected $values patch")
  }
  assert_eq(wire, patch.stringify())
  assert_true(
    patch
    is {
      "$values": {
        "email": "ab",
        "email.$error": "Missing @",
        "country": "jp",
        ..
      },
      ..
    },
    msg=wire,
  )
  guard patch is { "$values": Object(values), .. } else { fail("shape") }
  guard before.apply_values_patch(values) is Ok(applied) else {
    fail("apply failed")
  }
  assert_eq(applied.screen, typed.screen)
  // Clearing the error and selection also patches in place.
  let cleared = forms_page("ab", None, "", None)
  guard typed.diff_values_patch(cleared) is Some((patch2, _)) else {
    fail("expected clear patch")
  }
  assert_true(
    patch2 is { "$values": { "email.$error": Null, "country": Null, .. }, .. },
    msg=patch2.stringify(),
  )
  // Changing the choice list is structural.
  let reshaped = forms_page("a", None, "", Some("cn"), countries=[
    @ui.choice("cn", Literal("China")),
  ])
  assert_true(before.diff_values_patch(reshaped) is None)
  // Patches naming an unknown choice are rejected.
  assert_true(
    before.apply_values_patch({ "country": Json::string("zz") }) is Err(_),
  )
}

///|
test "audit rejects malformed search pickers" {
  let bad = @ui.search_picker(
    "p",
    Literal("Pick"),
    [
      @ui.choice("a", Literal("A")),
      @ui.choice("a", Literal("Again")),
      @ui.choice("", Literal("Blank")),
    ],
    selected="missing",
  )
  let issues = @ui.audit_safety(
    @ui.ui_screen("s", Literal("S"), [@ui.ui_section("m", [bad])]),
  )
  assert_true(
    issues.iter().any(i => i.contains("duplicate identifier 'a'")),
    msg=issues.join("\n"),
  )
  assert_true(issues.iter().any(i => i.contains("non-empty single lines")))
  assert_true(issues.iter().any(i => i.contains("not found in choices")))
  let empty = @ui.search_picker("e", Literal("Empty"), [])
  assert_true(
    @ui.audit_safety(
      @ui.ui_screen("s", Literal("S"), [@ui.ui_section("m", [empty])]),
    )
    .iter()
    .any(i => i.contains("at least 1 choice")),
  )
  let keys = @ui.collect_i18n_keys(
    @ui.ui_screen("s", Literal("S"), [
      @ui.ui_section("m", [
        @ui.text_field("f", Literal("F"), "", error=@ui.UiText::key("form.bad")),
        @ui.search_picker("c", Literal("C"), [
          @ui.choice(
            "x",
            @ui.UiText::key("choice.x"),
            detail=@ui.UiText::key("choice.x.detail"),
          ),
        ]),
      ]),
    ]),
  )
  assert_eq(keys, ["form.bad", "choice.x", "choice.x.detail"])
}
