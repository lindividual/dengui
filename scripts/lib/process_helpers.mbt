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
