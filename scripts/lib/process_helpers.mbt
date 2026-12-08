///|
pub async fn run_capture(
  program : String,
  args : Array[String],
  cwd : String,
) -> String {
  let result = @process.run(
    program,
    args,
    stdout=Collect,
    stderr=Collect,
    cwd~,
    accepted_exit_code=code => code == 0,
  )
  result.stdout_text()
}

///|
pub async fn run_capture_allow_failure(
  program : String,
  args : Array[String],
  cwd : String,
) -> String {
  let result = try
    @process.run(program, args, stdout=Collect, stderr=Collect, cwd~)
  catch {
    _ => return "unknown"
  } noraise {
    value => value
  }
  result.stdout_text().trim().to_owned()
}

///|
pub async fn run_ok(
  program : String,
  args : Array[String],
  cwd : String,
) -> Unit {
  @process.run(program, args, stdout=Discard, stderr=Discard, cwd~, accepted_exit_code=code => {
    code == 0
  })
  |> ignore
}

///|
/// Install and launch one Android Compose demo, forwarding its fixed in-app
/// debug port to a caller-chosen loopback port. Returns the adb binary chosen
/// for this machine so validation can keep using the same device selection.
pub async fn launch_android_demo(
  root : String,
  demo : String,
  port : Int32,
) -> String {
  let apk = root + "/dist/android-compose/" + demo + ".apk"
  require(
    @fs.exists(apk),
    "missing \{apk}; build it first with hosts/android-compose/build.sh \{demo} build",
  )
  let adb = choose_adb()
  run_ok(adb, ["wait-for-device"], root)
  run_ok(adb, ["install", "-r", apk], root)
  stop_android_demo(adb, root)
  run_ok(
    adb,
    ["shell", "am", "start", "-n", "ai.dengui.compose/.MainActivity"],
    root,
  )
  run_ok(adb, ["forward", "tcp:\{port}", "tcp:9879"], root)
  adb
}

///|
pub async fn stop_android_demo(adb : String, root : String) -> Unit {
  @process.run(
    adb,
    ["shell", "am", "force-stop", "ai.dengui.compose"],
    stdout=Discard,
    stderr=Discard,
    cwd=root,
    accepted_exit_code=_ => true,
  )
  |> ignore
}

///|
pub async fn choose_adb() -> String {
  match @env.get_env_var("ANDROID_HOME") {
    Some(home) => return home + "/platform-tools/adb"
    None => ()
  }
  match @env.get_env_var("HOME") {
    Some(home) => {
      let linux = home + "/Android/Sdk/platform-tools/adb"
      let mac = home + "/Library/Android/sdk/platform-tools/adb"
      if @fs.exists(linux) {
        linux
      } else if @fs.exists(mac) {
        mac
      } else {
        "adb"
      }
    }
    None => "adb"
  }
}
