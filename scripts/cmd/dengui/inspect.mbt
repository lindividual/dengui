///|
fn checked_locale(raw : String) -> String raise {
  let tag = raw.replace_all(old="_", new="-")
  require(@i18n.is_valid_locale_tag(tag), "invalid locale tag")
  tag
}

///|
fn safe_insets(value : Json) -> Array[Double] raise {
  let values : Array[Double] = @json.from_json(value)
  require(
    values.length() == 4 && values.all(n => n >= 0 && n.is_finite()),
    "expected four nonnegative safe area values (top, leading, bottom, trailing)",
  )
  values
}

///|
fn inset_argument(raw : String) -> Json? raise {
  if raw == "" {
    None
  } else {
    Some(@json.parse("[" + raw + "]"))
  }
}

///|
fn inspect_steps(
  input : String,
  width~ : String = "",
  height~ : String = "",
  safe_area~ : String = "",
  font_scale~ : String = "",
  reduce_motion~ : Bool = false,
  locale~ : String = "",
  color_scheme~ : String = "",
  explore~ : Bool = false,
) -> Array[Json] raise {
  let steps : Array[Json] = []
  if width != "" {
    let env : Map[String, Json] = { "cmd": "viewport", "rev": 1 }
    for
      key, raw in { "width": width, "height": height, "font_scale": font_scale } {
      if raw == "" {
        continue
      }
      let number = @json.parse(raw) catch { _ => Json::null() }
      guard number is Number(n, ..) && n > 0 && n.is_finite() else {
        fail("expected positive " + key)
      }
      env[key] = number
    }
    if inset_argument(safe_area) is Some(values) {
      let edges = safe_insets(values)
      let area : Map[String, Json] = Map([])
      for i, side in ["top", "leading", "bottom", "trailing"] {
        area[side] = Json(edges[i])
      }
      env["safe_area"] = Json::object(area)
    }
    if reduce_motion {
      env["reduce_motion"] = true
    }
    if locale != "" {
      env["locale"] = Json(checked_locale(locale))
    }
    if color_scheme != "" {
      require(
        color_scheme == "light" || color_scheme == "dark",
        "expected --color-scheme light or dark",
      )
      env["color_scheme"] = Json(color_scheme)
    }
    steps.push(Json::object(env))
    if input == "" && !explore {
      steps.push({ "cmd": "layout" })
    }
  } else {
    require(
      height == "" &&
      safe_area == "" &&
      font_scale == "" &&
      !reduce_motion &&
      locale == "" &&
      color_scheme == "",
      "viewport overrides require --width",
    )
  }
  if explore {
    require(
      input == "",
      "--explore cannot be combined with --commands or --script",
    )
    steps.push({ "cmd": "explore" })
  } else if input == "" {
    steps.push({ "cmd": "content" })
  } else {
    match @json.parse(input) {
      Array(batch) => steps.append(batch)
      Object(_) as command => steps.push(command)
      _ => fail("expected a UI command object or array")
    }
  }
  steps
}

///|
async fn run_inspect(matches : @argparse.Matches) -> Unit {
  let cwd = @env.current_dir().unwrap_or(".")
  let input = project_input(cwd, matches)
  defer @async.protect_from_cancel(() => input.close())
  let root = input.root
  let project = input.project
  let path = opt_value(matches, "script")
  let inline = opt_value(matches, "commands")
  let live = flag_set(matches, "stdio")
  let explore = flag_set(matches, "explore")
  let strings_arg = opt_value(matches, "strings")
  require(
    !live || (path == "" && inline == "" && !explore),
    "--stdio takes commands from standard input only",
  )
  require(path == "" || inline == "", "pass either --commands or --script")
  require(
    !explore || (path == "" && inline == ""),
    "--explore cannot be combined with --commands or --script",
  )
  require(
    @fs.exists(root + "/agent/moon.pkg"),
    "missing agent/moon.pkg. Use the agent entry from dengui new --ui",
  )
  let strings_path = if strings_arg == "" {
    ""
  } else {
    let resolved = @lib.resolve_path(cwd, strings_arg)
    require(@fs.exists(resolved), "missing strings catalog: " + resolved)
    match @i18n.parse_strings(@fs.read_text(resolved)) {
      Ok(_) => resolved
      Err(err) => fail("invalid strings catalog '" + resolved + "': " + err)
    }
  }
  let steps = inspect_steps(
    if path == "" {
      inline
    } else {
      @fs.read_text(path)
    },
    width=opt_value(matches, "width"),
    height=opt_value(matches, "height"),
    safe_area=opt_value(matches, "safe-area"),
    font_scale=opt_value(matches, "font-scale"),
    reduce_motion=flag_set(matches, "reduce-motion"),
    locale=opt_value(matches, "locale"),
    color_scheme=opt_value(matches, "color-scheme"),
    explore~,
  )
  if live {
    let args = [
      "run",
      "-q",
      "--target",
      "native",
      "agent",
      "--",
      project.slice,
      "--stdio",
    ]
    if steps.get(0) is Some({ "cmd": "viewport", .. } as viewport) {
      args.push(viewport.stringify())
    }
    if strings_path != "" {
      args.push("--strings")
      args.push(strings_path)
    }
    let child = @process.run(
      "moon",
      args,
      cwd=root,
      stdin=Inherit,
      stdout=Inherit,
      stderr=Inherit,
      accepted_exit_code=_ => true,
    )
    require(
      child.exit_code == 0,
      "interactive inspection exited with code \{child.exit_code}. Use the current agent entry from dengui new --ui",
    )
    return
  }
  let temp = @fs.tmpdir(prefix="dengui-inspect")
  defer @fs.remove(temp, recursive=true, allow_missing=true)
  let script = temp + "/commands.json"
  @fs.write_text(script, Json::array(steps).stringify())
  let args = [
    "run",
    "-q",
    "--target",
    "native",
    "agent",
    "--",
    project.slice,
    script,
  ]
  if strings_path != "" {
    args.push("--strings")
    args.push(strings_path)
  }
  let log = run_cmd_checked("moon", args, root)
  let last = log.trim().split("\n").to_array().last()
  guard last is Some(line) && @json.parse(line) is { "ok": ok, .. } else {
    fail("expected an inspection report from agent/main.mbt")
  }
  println(line)
  require(
    ok == true,
    "UI inspection failed. See the JSON report for the failed command",
  )
}
