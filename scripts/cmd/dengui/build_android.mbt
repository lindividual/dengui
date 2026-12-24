///|
fn android_loads_aligned(headers : String) -> Bool {
  let mut seen = false
  for row in headers.split("\n") {
    let line = row.trim()
    if !line.has_prefix("LOAD ") {
      continue
    }
    guard line.split(" ").to_array().last() is Some(raw) && raw.has_prefix("0x") else {
      return false
    }
    let alignment = @string.parse_uint64(raw[2:], radix=16) catch {
      _ => return false
    }
    if alignment < 16384UL || alignment % 16384UL != 0UL {
      return false
    }
    seen = true
  }
  seen
}

///|
async fn check_apk_alignment(home : String, apk : String) -> Unit {
  let tools = home + "/build-tools"
  let versions = @fs.readdir(tools, sort=true)
  for version in versions.rev_iter() {
    let binary = tools + "/" + version + "/zipalign"
    guard version.split(".").next() is Some(major) &&
      (@string.parse_int(major) catch { _ => 0 }) >= 35 &&
      @fs.exists(binary) else {
      continue
    }
    ignore(run_cmd_checked(binary, ["-c", "-P", "16", "4", apk], home))
    return
  }
  fail("Android build tools 35 or newer required for APK alignment checks")
}

///|
async fn android_home() -> String {
  for path in android_sdk_candidates() {
    if @fs.exists(path + "/platforms/android-36/android.jar") {
      return path
    }
  }
  fail(
    "Android SDK platform 36 not found. Set ANDROID_HOME to your SDK directory",
  )
}

///|
async fn gradle_executable(
  sdk : String,
  home~ : String? = @env.get_env_var("GRADLE_HOME"),
  offline~ : Bool = @env.get_env_var("DENGUI_GRADLE_OFFLINE") == Some("1"),
) -> String {
  let dir = sdk + "/_build/gradle-dist"
  let bin = dir + "/gradle-8.13/bin/gradle"
  if @fs.exists(bin) {
    return bin
  }
  if home is Some(path) &&
    path != "" &&
    @fs.exists(path + "/lib/gradle-launcher-8.13.jar") &&
    @fs.exists(path + "/bin/gradle") {
    return path + "/bin/gradle"
  }
  require(
    !offline,
    "Offline build requires Gradle 8.13. Set GRADLE_HOME to that distribution or provision " +
    bin,
  )
  @fs.mkdir(dir, recursive=true, allow_existing=true)
  let zip = dir + "/gradle-8.13-bin.zip"
  let sha = "20f1b1176237254a6fc204d8434196fa11a4cfb387567519c61556e8710aed78"
  ignore(
    run_cmd_checked(
      "curl",
      [
        "-fsSL", "-o", zip, "https://services.gradle.org/distributions/gradle-8.13-bin.zip",
      ],
      dir,
    ),
  )
  let sum = if @fs.exists("/usr/bin/shasum") {
    run_cmd_checked("/usr/bin/shasum", ["-a", "256", zip], dir)
  } else {
    run_cmd_checked("sha256sum", [zip], dir)
  }
  require(sum.has_prefix(sha + " "), "Gradle 8.13 SHA-256 mismatch")
  ignore(run_cmd_checked("unzip", ["-q", "-o", zip, "-d", dir], dir))
  bin
}

///|
async fn AppBuild::android(
  self : AppBuild,
  abis : Array[String],
  release~ : Bool,
  benchmark~ : Bool,
  capture~ : Bool = false,
) -> String {
  let home = android_home()
  let build = self.root + "/_build/dengui-gradle"
  let jni = self.root + "/_build/dengui-app/jniLibs"
  let symbols = if release || benchmark {
    Some(self.root + "/_build/dengui-app/native-symbols")
  } else {
    None
  }
  android_libraries(
    self.root,
    self.project.entry,
    self.sdk,
    jni,
    abis,
    release || benchmark,
    symbols?,
  )
  let (mode, apk, suffix, task) = if capture {
    ("capture", "app-capture.apk", "-capture.apk", ":app:assembleCapture")
  } else if benchmark {
    (
      "benchmark", "app-benchmark.apk", "-benchmark.apk", ":app:assembleBenchmark",
    )
  } else if release {
    (
      "release", "app-release-unsigned.apk", "-release-unsigned.apk", ":app:assembleRelease",
    )
  } else {
    ("debug", "app-debug.apk", ".apk", ":app:assembleDebug")
  }
  let args = ["--no-daemon", "--console=plain", task]
  if @env.get_env_var("DENGUI_GRADLE_OFFLINE") == Some("1") {
    args.push("--offline")
  }
  let env : Map[String, String] = {
    "ANDROID_HOME": home,
    "ABI": abis.join(","),
    "DENGUI_ANDROID_EXAMPLE": "semantic",
    "DENGUI_APP_ID": self.project.id,
    "DENGUI_APP_NAME": self.project.name,
    "DENGUI_APP_SLICE": self.project.slice,
    "DENGUI_APP_BUILD": build,
    "DENGUI_APP_JNI": jni,
  }
  ignore(
    run_cmd_checked(
      gradle_executable(self.sdk),
      args,
      self.sdk + "/hosts/android",
      extra_env=env,
    ),
  )
  let src = build + "/outputs/apk/" + mode + "/" + apk
  check_apk_alignment(home, src)
  let path = self.out + "/" + self.project.id + suffix
  @fs.mkdir(self.out, recursive=true, allow_existing=true)
  @fs.write_binary(path, @fs.read_binary(src))
  if symbols is Some(dir) {
    let map = build + "/outputs/mapping/" + mode + "/mapping.txt"
    @fs.write_binary(path + ".mapping.txt", @fs.read_binary(map))
    ignore(
      run_cmd_checked(
        "zip",
        ["-q", "-X", path + ".symbols.zip"] +
        abis.map(abi => abi + "/libdeng_core.so"),
        dir,
      ),
    )
  }
  path
}
