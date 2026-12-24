///|
fn booted_ios(devices : Json, wanted : String) -> String raise {
  guard devices is { "devices": Object(groups), .. } else {
    fail("expected simulator device list")
  }
  let matches = []
  for platform, devices in groups {
    if platform.has_prefix("com.apple.CoreSimulator.SimRuntime.iOS-") &&
      devices is Array(items) {
      for item in items {
        if item
          is { "state": "Booted", "udid": String(id), "isAvailable": true, .. } &&
          (wanted == "" || id.to_lower() == wanted.to_lower()) {
          matches.push(id)
        }
      }
    }
  }
  guard matches is [id] else {
    fail(
      "select one booted iOS simulator with --device-id <UDID> or DENGUI_SIMULATOR_UDID",
    )
  }
  id
}

///|
fn attachment_name(manifest : Json, name : String) -> String raise {
  guard manifest is Array(tests) else { fail("expected XCTest attachments") }
  let matches = []
  for item in tests {
    if item is { "attachments": Array(files), .. } {
      for file in files {
        if file
          is {
            "exportedFileName": String(path),
            "suggestedHumanReadableName": String(title),
            ..
          } &&
          title.contains(name) &&
          path != "" &&
          !path.contains("/") &&
          !path.contains("\\") &&
          path != "." &&
          path != ".." {
          matches.push(path)
        }
      }
    }
  }
  guard matches is [path] else {
    fail("missing or ambiguous XCTest attachment " + name)
  }
  path
}

///|
async fn AppBuild::capture_ios(
  self : AppBuild,
  artifacts : Map[CaptureArtifact, String],
  dir : String,
  device : String,
  options : CaptureOptions,
) -> Json {
  let wanted = if device == "" {
    @env.get_env_var("DENGUI_SIMULATOR_UDID").unwrap_or("")
  } else {
    device
  }
  let devices = run_cmd_checked(
    "xcrun",
    ["simctl", "list", "devices", "booted", "--json"],
    dir,
  )
  let id = booted_ios(@json.parse(devices), wanted)
  let bundle = self.project.id
  let runner = bundle + ".tests"
  let host = self.sdk + "/hosts/ios/"
  let yml = @fs.read_text(host + "capture-tests.yml").replace(
    old="__RUNNER_BUNDLE__",
    new=runner,
  )
  @fs.write_text(dir + "/project.yml", yml)
  @fs.write_text(
    dir + "/CaptureUITests.swift",
    @fs.read_text(host + "CaptureUITests.swift"),
  )
  @fs.write_text(
    dir + "/request.json",
    options.native_request(bundle~).stringify(),
  )
  ignore(run_cmd_checked("xcodegen", ["generate"], dir))
  let app = build_once(artifacts, SimulatorApp, () => {
    self.apple(mac=false, device=false, capture=true)
  })
  let style = if options.dark { "Dark" } else { "Light" }
  ignore(
    run_cmd_checked(
      "plutil",
      [
        "-replace",
        "UIUserInterfaceStyle",
        "-string",
        style,
        app + "/Info.plist",
      ],
      dir,
    ),
  )
  let installed = run_cmd_checked("xcrun", ["simctl", "listapps", id], dir)
  require(
    !installed.contains(bundle),
    "temporary simulator bundle ID already exists",
  )
  defer @async.protect_from_cancel(() => {
    @async.with_timeout(20000, () => {
      for temporary in [bundle, runner + ".xctrunner"] {
        ignore(
          @process.run(
            "xcrun",
            ["simctl", "uninstall", id, temporary],
            stdout=Discard,
            stderr=Discard,
            accepted_exit_code=_ => true,
          ),
        )
      }
      let remaining = run_cmd_checked("xcrun", ["simctl", "listapps", id], dir)
      require(
        !remaining.contains(bundle),
        "could not remove temporary simulator package " + bundle,
      )
    })
  })
  ignore(run_cmd_checked("xcrun", ["simctl", "install", id, app], dir))
  let args = [
    "-project",
    "Capture.xcodeproj",
    "-scheme",
    "Capture",
    "-destination",
    "platform=iOS Simulator,id=" + id,
    "-parallel-testing-enabled",
    "NO",
    "-derivedDataPath",
    dir + "/derived",
    "-resultBundlePath",
    dir + "/run.xcresult",
    "test",
  ]
  let run = @async.with_timeout(180000, () => {
    @process.run("xcodebuild", args, cwd=dir, stdout=Collect, stderr=Collect, accepted_exit_code=_ => {
      true
    })
  })
  if run.exit_code != 0 {
    let log = run.stdout_text() + run.stderr_text()
    let marker = "Expected one visible, enabled control with ID "
    if log.split(marker).nth(1) is Some(reason) &&
      reason.split("\n").next() is Some(detail) {
      fail("iOS capture failed: " + marker + detail.to_owned())
    }
    fail("iOS capture failed\n" + log[(log.length() - 3000).max(0):].to_owned())
  }
  let files = dir + "/attachments/"
  ignore(
    run_cmd_checked(
      "xcrun",
      [
        "xcresulttool", "export", "attachments", "--path", "run.xcresult", "--output-path",
        files,
      ],
      dir,
    ),
  )
  let manifest = @json.parse(@fs.read_text(files + "manifest.json"))
  let image = attachment_name(manifest, "dengui-window")
  let data = attachment_name(manifest, "dengui-report")
  let home = run_cmd_checked(
      "xcrun",
      ["simctl", "get_app_container", id, bundle, "data"],
      dir,
    )
    .trim()
    .to_owned()
  let screen = @json.parse(
    @fs.read_text(home + "/Documents/dengui-screen.json"),
  )
  guard @json.parse(@fs.read_text(files + data)) is Object(fields) &&
    screen
    is {
      "screen": String(name),
      "dark": dark,
      "locale": locale,
      "rtl": rtl,
      "font_scale": font,
      "reduce_motion": reduced,
      "dynamic_type": category,
      "activations": count,
      "sheet": sheet,
      "split": split,
      ..
    } &&
    name != "" else {
    fail("missing iOS capture metadata")
  }
  @fs.write_binary(dir + "/view.png", @fs.read_binary(files + image))
  fields["screen"] = Json(name)
  fields["sheet"] = sheet
  fields["split"] = split
  fields["dark"] = dark
  fields["locale"] = locale
  fields["rtl"] = rtl
  fields["font_scale"] = font
  fields["reduce_motion"] = reduced
  fields["dynamic_type"] = category
  fields["activations"] = count
  fields["device"] = Json(id)
  Json::object(fields)
}
