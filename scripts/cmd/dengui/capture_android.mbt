///|
fn emulator_serial(value : String) -> Bool {
  value.has_prefix("emulator-") &&
  value.length() > 9 &&
  value[9:].iter().all(c => c.is_ascii_digit())
}

///|
async fn AppBuild::capture_android(
  self : AppBuild,
  artifacts : Map[CaptureArtifact, String],
  dir : String,
  device : String,
  options : CaptureOptions,
) -> Json {
  let id = if device == "" {
    @env.get_env_var("ANDROID_SERIAL").unwrap_or("")
  } else {
    device
  }
  require(
    emulator_serial(id),
    "select an Android emulator with --device-id emulator-... or ANDROID_SERIAL",
  )
  let adb = @lib.choose_adb()
  let serial = ["-s", id]
  let bundle = self.project.id
  let prop = serial + ["shell", "getprop"]
  let abi = @async.with_timeout(15000, () => {
    require(
      run_cmd_checked(adb, prop + ["ro.kernel.qemu"], dir).trim() == "1",
      "capture requires an Android emulator",
    )
    run_cmd_checked(adb, prop + ["ro.product.cpu.abi"], dir).trim().to_owned()
  })
  require(
    @lib.android_abi_triple(abi) is Some(_),
    "unsupported emulator ABI " + abi,
  )
  let apk = build_once(artifacts, EmulatorApk(abi), () => {
    let build = { ..self, out: self.out + "/" + abi, }
    build.android([abi], release=false, benchmark=false, capture=true)
  })
  let request = options.native_request().stringify()
  let input = dir + "/request.json"
  @fs.write_text(input, request)
  @async.with_timeout(120000, () => {
    let installed = run_cmd_checked(
      adb,
      serial + ["shell", "pm", "list", "packages", bundle],
      dir,
    )
    require(
      !installed.contains(bundle),
      "temporary emulator bundle ID already exists",
    )
    defer @async.protect_from_cancel(() => {
      @async.with_timeout(20000, () => {
        let packages = serial + ["shell", "pm", "list", "packages", bundle]
        if run_cmd_checked(adb, packages, dir).contains(bundle) {
          ignore(run_cmd_checked(adb, serial + ["uninstall", bundle], dir))
          require(
            !run_cmd_checked(adb, packages, dir).contains(bundle),
            "could not remove temporary emulator package " + bundle,
          )
        }
      })
    })
    let result = run_cmd_checked(
      adb,
      serial + ["install", "-t", "--no-incremental", apk],
      dir,
    )
    require(
      result.contains("Success"),
      "could not install emulator capture package",
    )
    let transfer = @process.run(
      adb,
      serial + ["shell", "-T", "run-as", bundle, "tee", "dengui-capture.json"],
      stdin=FromFile(input),
      stdout=Collect,
      stderr=Collect,
      accepted_exit_code=_ => true,
    )
    require(
      transfer.exit_code == 0 && transfer.stdout_text() == request,
      "could not write the emulator capture request",
    )
    let run = run_cmd_checked(
      adb,
      serial +
      [
        "shell",
        "am",
        "instrument",
        "-w",
        "-r",
        bundle + "/ai.dengui.compose.CaptureTests",
      ],
      dir,
    )
    require(
      run.trim().has_suffix("INSTRUMENTATION_CODE: -1"),
      "Android capture failed\n" + run,
    )
    let read = serial + ["exec-out", "run-as", bundle, "cat"]
    let raw = run_cmd_checked(adb, read + ["files/dengui-report.json"], dir)
    guard @json.parse(raw) is Object(fields) &&
      fields.get("screen") is Some(String(name)) &&
      name != "" else {
      fail("missing Android capture metadata")
    }
    let image = @process.Cmd(adb, read + ["files/dengui-window.png"], accepted_exit_code=code => {
        code == 0
      })
      .run(stdout=Collect)
      .stdout_binary()
    @fs.write_binary(dir + "/view.png", image)
    fields["device"] = Json(id)
    Json::object(fields)
  })
}
