///|
priv enum WindowCheck {
  Screen(String)
  Sheet(Json)
  Split(Bool)
  Visible(String, Bool?)
  Hidden(String)
  LeftOf(String, String)
  Above(String, String)
  MinSize(String, Double, Double)
  Aligned(String, String, String)
}

///|
priv struct WindowCase {
  name : String
  spec : CaptureSpec
  checks : Array[WindowCheck]
}

///|
fn matrix_fields(
  value : Json,
  keys : Array[String],
  context : String,
) -> Map[String, Json] raise {
  guard value is Object(fields) else { fail("expected object for " + context) }
  for key, item in fields {
    require(keys.contains(key), "unknown " + context + " field " + key)
    require(
      item != Json::null() || key == "sheet",
      "unexpected null in " + context + "." + key,
    )
  }
  fields
}

///|
fn window_checks(raw : Json) -> Array[WindowCheck] raise {
  let fields = matrix_fields(
    raw,
    [
      "screen", "sheet", "split", "visible", "hidden", "enabled", "disabled", "left_of",
      "above", "min_size", "aligned",
    ],
    "expect",
  )
  let checks = []
  for field, values in fields {
    match field {
      "screen" => {
        guard values is String(screen) && screen != "" else {
          fail("expected nonempty screen ID")
        }
        checks.push(Screen(screen))
      }
      "sheet" => {
        require(
          valid_presentation(values, false),
          "expected a sheet ID or null",
        )
        checks.push(Sheet(values))
      }
      "split" => checks.push(Split(@json.from_json(values)))
      "min_size" => {
        guard values is Object(sizes) && !sizes.is_empty() else {
          fail("expected min_size to map control IDs to [width, height]")
        }
        for id, size in sizes {
          guard id != "" &&
            size is [Number(w, ..), Number(h, ..)] &&
            w > 0 &&
            w.is_finite() &&
            h > 0 &&
            h.is_finite() else {
            fail("expected positive width and height for min_size " + id)
          }
          checks.push(MinSize(id, w, h))
        }
      }
      "aligned" => {
        let axes = matrix_fields(
          values,
          [
            "left", "right", "top", "bottom", "center_x", "center_y", "width", "height",
          ],
          "aligned",
        )
        require(!axes.is_empty(), "expected alignment checks")
        for axis, pairs in axes {
          let targets : Array[(String, String)] = @json.from_json(pairs)
          require(!targets.is_empty(), "expected pairs for aligned " + axis)
          for (a, b) in targets {
            require(
              a != "" && b != "" && a != b,
              "expected two distinct IDs for aligned " + axis,
            )
            checks.push(Aligned(axis, a, b))
          }
        }
      }
      "left_of" | "above" => {
        let pairs : Array[(String, String)] = @json.from_json(values)
        for pair in pairs {
          let (a, b) = pair
          require(
            a != "" && b != "" && a != b,
            "expected two distinct IDs for " + field,
          )
          checks.push(
            if field == "left_of" {
              LeftOf(a, b)
            } else {
              Above(a, b)
            },
          )
        }
      }
      _ => {
        let ids : Array[String] = @json.from_json(values)
        for id in ids {
          require(id != "", "expected nonempty ID in " + field)
          checks.push(
            match field {
              "visible" => Visible(id, None)
              "hidden" => Hidden(id)
              _ => Visible(id, Some(field == "enabled"))
            },
          )
        }
      }
    }
  }
  checks
}

///|
fn window_cases(raw : Json) -> Array[WindowCase] raise {
  let fields = matrix_fields(raw, ["taps", "expect", "cases"], "matrix")
  guard fields.get("cases") is Some(Array(items)) && !items.is_empty() else {
    fail("expected a nonempty cases array")
  }
  let base = window_checks(fields.get("expect").unwrap_or({}))
  let common : Array[String] = @json.from_json(fields.get("taps").unwrap_or([]))
  require(common.all(id => id != ""), "expected nonempty control IDs")
  let names : Map[String, Bool] = Map([])
  let cases = []
  for item in items {
    let params = matrix_fields(
      item,
      [
        "name", "target", "device_id", "width", "height", "dark", "taps", "expect",
        "safe_area", "font_scale", "reduce_motion", "locale", "rtl",
      ],
      "case",
    )
    guard item is { "name": String(name), "target": String(target), .. } else {
      fail("each case needs a name and a target")
    }
    let slug = name.to_lower()
    require(
      name.length() <= 80 &&
      name.iter().next() is Some(first) &&
      (first.is_ascii_alphabetic() || first.is_ascii_digit()) &&
      name
      .iter()
      .all(c => {
        c.is_ascii_alphabetic() || c.is_ascii_digit() || c == '_' || c == '-'
      }) &&
      !names.contains(slug),
      "expected a unique case name using letters, digits, - or _: " + name,
    )
    names[slug] = true
    let spec = capture_spec(
      target,
      width=params.get("width").map(v => v.stringify()).unwrap_or(""),
      height=params.get("height").map(v => v.stringify()).unwrap_or(""),
      device=@json.from_json(params.get("device_id").unwrap_or("")),
      dark=@json.from_json(params.get("dark").unwrap_or(false)),
      locale=@json.from_json(params.get("locale").unwrap_or("")),
      rtl=@json.from_json(params.get("rtl").unwrap_or(false)),
      safe_area?=params.get("safe_area"),
      font_scale=params.get("font_scale").map(v => v.stringify()).unwrap_or(""),
      reduce_motion=@json.from_json(
        params.get("reduce_motion").unwrap_or(false),
      ),
      taps=common + @json.from_json(params.get("taps").unwrap_or([])),
    )
    let checks = base + window_checks(params.get("expect").unwrap_or({}))
    cases.push({ name, spec, checks, })
  }
  cases
}

///|
fn ControlFrame::coordinate(self : ControlFrame, axis : String) -> Double {
  match axis {
    "left" => self.x
    "top" => self.y
    "right" => self.x + self.width
    "bottom" => self.y + self.height
    "center_x" => self.x + self.width / 2
    "center_y" => self.y + self.height / 2
    "width" => self.width
    _ => self.height
  }
}

///|
fn check_window(
  screen : Json,
  frames : Array[ControlFrame],
  checks : Array[WindowCheck],
  sheet~ : Json = Json::null(),
  split~ : Json = false,
) -> Array[String] {
  let issues = []
  let controls : Map[String, Array[ControlFrame]] = Map([])
  for control in frames {
    match controls.get(control.id) {
      Some(xs) => xs.push(control)
      None => controls[control.id] = [control]
    }
  }
  fn unique(id : String) -> ControlFrame? {
    let matches = controls.get(id).unwrap_or([])
    guard matches is [one] else {
      issues.push("expected one visible \{id}, found \{matches.length()}")
      return None
    }
    Some(one)
  }
  for check in checks {
    match check {
      Screen(id) =>
        if screen != Json(id) {
          issues.push("expected screen \{id}, found " + screen.stringify())
        }
      Sheet(id) =>
        if sheet != id {
          issues.push(
            "expected sheet " + id.stringify() + ", found " + sheet.stringify(),
          )
        }
      Split(expected) =>
        if split != Json(expected) {
          issues.push("expected split=\{expected}, found " + split.stringify())
        }
      Hidden(id) =>
        if controls.contains(id) {
          issues.push("expected hidden \{id}")
        }
      Visible(id, enabled) =>
        if unique(id) is Some(frame) &&
          enabled is Some(expected) &&
          frame.enabled != expected {
          issues.push("expected \{id} enabled=\{expected}")
        }
      MinSize(id, w, h) =>
        if unique(id) is Some(frame) && (frame.width < w || frame.height < h) {
          issues.push(
            "expected \{id} at least \{w}×\{h}, found \{frame.width}×\{frame.height}",
          )
        }
      Aligned(axis, a, b) => {
        let first = unique(a)
        let second = unique(b)
        if first is Some(x) && second is Some(y) {
          let delta = (x.coordinate(axis) - y.coordinate(axis)).abs()
          if delta > 1 {
            issues.push(
              "expected aligned \{axis} for \{a} and \{b}, difference \{delta}",
            )
          }
        }
      }
      LeftOf(a, b) | Above(a, b) => {
        let first = unique(a)
        let second = unique(b)
        if first is Some(x) && second is Some(y) {
          if check is LeftOf(_, _) {
            if x.x + x.width > y.x {
              issues.push("expected \{a} left of \{b}")
            }
          } else if x.y + x.height > y.y {
            issues.push("expected \{a} above \{b}")
          }
        }
      }
    }
  }
  issues
}

///|
fn select_windows(
  cases : Array[WindowCase],
  only : String?,
) -> Array[WindowCase] raise {
  guard only is Some(names) else { return cases }
  let wanted : Map[String, Bool] = Map([])
  for part in names.split(",") {
    let name = part.trim().to_owned()
    require(
      name != "" && !wanted.contains(name),
      "expected distinct nonempty case names for --only",
    )
    require(
      cases.any(item => item.name == name),
      "unknown window case: " + name,
    )
    wanted[name] = true
  }
  cases.filter(item => wanted.contains(item.name))
}

///|
fn render_issue(raw : String) -> String {
  let line = raw.split("\n").next().unwrap_or("")
  let reason = line.split("FAILED: ").to_array().last().unwrap_or(line)
  if reason == "iOS capture failed" {
    if raw.contains("DecodingError.") {
      return "iOS capture could not decode its request"
    }
    if raw.contains("Control frames are still moving") {
      return "iOS capture could not find a stable layout"
    }
  }
  if reason == "Android capture failed" {
    if raw.contains("shortMsg=Process crashed.") {
      return "Android capture process crashed"
    }
    if raw.contains("Expected one visible, enabled control with ID ") {
      return "Android capture could not find one visible, enabled tap target"
    }
    if raw.contains("Controls changed while capturing the window") {
      return "Android capture could not find a stable layout"
    }
  }
  if reason.has_prefix("command failed (exit ") {
    let parts = reason.split("):").next().unwrap_or("").split("exit ")
    if parts.nth(1) is Some(code) {
      let exit_code = @string.parse_int(code) catch {
        _ => return "renderer process failed"
      }
      return "renderer process exited with code \{exit_code}"
    }
    return "renderer process failed"
  }
  if reason.contains("/") ||
    reason.contains("\\") ||
    reason.length() > 300 ||
    reason.trim() == "" {
    return "renderer failed. Run the case alone for the full diagnostic"
  }
  reason.to_owned()
}

///|
async fn run_verify(matches : @argparse.Matches) -> Unit {
  let path = opt_value(matches, "matrix")
  require(path != "", "verify requires --matrix <file.json>")
  let keep_going = flag_set(matches, "keep-going")
  let only = match matches.values.get("only") {
    None => None
    Some([names]) => Some(names)
    _ => fail("pass --only once with a comma-separated list")
  }
  let cases = select_windows(
    window_cases(@json.parse(@fs.read_text(path))),
    only,
  )
  let cwd = @env.current_dir().unwrap_or(".")
  let input = project_input(cwd, matches)
  defer @async.protect_from_cancel(() => input.close())
  let sdk = resolve_dengui_dir(cwd, opt_value(matches, "dengui-dir"))
  let run = CaptureRun::new(input, sdk)
  defer @async.protect_from_cancel(() => run.close())
  let out = opt_value(matches, "out")
  let dest = if out == "" {
    input.output_root + "/verify/\{@env.now()}"
  } else {
    @lib.normalize_path(@lib.resolve_path(cwd, out))
  }
  require(!@fs.exists(dest), "choose a new verify output directory: " + dest)
  @fs.mkdir(parent_dir(dest), recursive=true, allow_existing=true)
  let stage = parent_dir(dest) + "/.dengui-verify-" + @lib.base_name(run.root)
  @fs.mkdir(stage)
  errdefer @async.protect_from_cancel(() => {
    @fs.remove(stage, recursive=true, allow_missing=true)
  })
  let cards = []
  let results : Array[Json] = []
  let failures = []
  for item in cases {
    let image = run.render(item.spec) catch {
      err => {
        if @async.is_being_cancelled() {
          raise err
        }
        if !keep_going {
          fail("failed to render \{item.name}: \{err}")
        }
        let issue = render_issue(err.to_string())
        failures.push(item.name)
        results.push({
          "name": Json(item.name),
          "target": Json(item.spec.target),
          "taps": Json(item.spec.options.taps),
          "ok": false,
          "failure_kind": "render",
          "issues": [Json(issue)],
          "path": Json::null(),
        })
        cards.push(render_failure_card(item, issue))
        continue
      }
    }
    let fields = image.fields
    let issues = check_window(
      fields["screen"],
      image.frames,
      item.checks,
      sheet=fields["sheet"],
      split=fields["split"],
    )
    if !issues.is_empty() {
      failures.push(item.name)
      fields["failure_kind"] = "expectation"
    }
    let file = item.name + ".png"
    @fs.write_binary(stage + "/" + file, image.png, create_mode=CreateNew)
    fields["ok"] = Json(issues.is_empty())
    fields["issues"] = Json(issues)
    fields["name"] = Json(item.name)
    fields["taps"] = Json(item.spec.options.taps)
    fields["path"] = Json(file)
    cards.push(window_card(item, image, file, issues))
    results.push(Json::object(fields))
  }
  let failed = failures.length()
  let report : Json = {
    "ok": Json(failed == 0),
    "failed": Json(failed),
    "failed_cases": Json(failures),
    "app": Json(input.project.name),
    "cases": Json::array(results),
  }
  @fs.write_text(stage + "/report.json", report.stringify(indent=2) + "\n")
  let css = @fs.read_text(sdk + "/scripts/templates/ui/verify.css")
  @fs.write_text(
    stage + "/index.html",
    window_gallery(input.project.name, css, cards, failed),
  )
  @fs.rename(stage, dest, replace=false)
  let response : Json = {
    "ok": Json(failed == 0),
    "failed": Json(failed),
    "failed_cases": Json(failures),
    "count": Json(cases.length()),
    "report": Json(dest + "/report.json"),
    "gallery": Json(dest + "/index.html"),
  }
  println(response.stringify())
  require(
    failed == 0,
    "\{failed} window checks failed. See " + dest + "/report.json",
  )
}
