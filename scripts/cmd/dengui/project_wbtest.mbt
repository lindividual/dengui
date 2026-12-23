///|
fn sample_project() -> Project {
  {
    name: "Moon & 星",
    id: "org.example.book2",
    entry: "client/app",
    slice: "home.page-1",
    linked_web: None,
    web_slots: None,
  }
}

///|
test "existing projects use independent web modules unless they opt in" {
  let old : Project = @json.from_json({
    "name": "Inbox",
    "entry": "app",
    "id": "org.example.inbox",
    "slice": "main",
  })
  old.validate()
  assert_eq(old.linked_web, None)
  let generated = source_project("inbox.mbt")
  let decoded : Project = @json.from_json(Json(generated))
  assert_eq(decoded.linked_web, Some(true))
}

///|
test "validate UI metadata before generating files or invoking tools" {
  let p = sample_project()
  p.validate()
  for name in ["", " ", "Multi\nline", "tab\t"] {
    @test.assert_raise(() => Project::validate({ ..p, name, }))
  }
  for
    id in [
      "example", "org.2bad", ".app", "a.b.", "example.app-name", "org..app",
    ] {
    @test.assert_raise(() => Project::validate({ ..p, id, }))
  }
  for
    entry in ["", ".", "a/../b", "/app", "a//b", "app/", "-app", "client\\app"] {
    @test.assert_raise(() => Project::validate({ ..p, entry, }))
  }
  for slice in ["", "one/two", "__proto__", "a\"b"] {
    @test.assert_raise(() => Project::validate({ ..p, slice, }))
  }
  Project::validate({ ..p, web_slots: Some("web/slots.js") })
  Project::validate({ ..p, web_slots: Some("slots.mjs") })
  for bad_slots in ["", "../slots.js", "/abs/slots.js", "web/slots.ts", "-slots.js", "a//b.js"] {
    @test.assert_raise(() => Project::validate({ ..p, web_slots: Some(bad_slots), }))
  }
  assert_eq(escape_markup("\"甲<&>'"), "&quot;甲&lt;&amp;&gt;&#39;")
  assert_true(p.plist(mac=true).contains("Moon &amp; 星"))
  assert_true(p.plist(mac=false).contains("DenguiSlice"))
  assert_false(p.plist(mac=true).contains("UIDeviceFamily"))
  assert_true(
    p.plist(mac=false).contains("<integer>1</integer><integer>2</integer>"),
  )
  assert_true(
    p.plist(mac=false).contains("UISupportedInterfaceOrientations~ipad"),
  )
  assert_true(
    p.plist(mac=false).contains("UIInterfaceOrientationLandscapeLeft"),
  )
  assert_eq(project_id("/a/1-App", ""), "org.example.app1app")
  assert_eq(project_id("/中文", "org.example.zh"), "org.example.zh")
  @test.assert_raise(() => project_id("/中文", ""))
  assert_eq(sdk_relative_to("/x/demo/app", "/x/sdk"), "../../sdk")
  assert_eq(sdk_relative_to("/x/demo", "/x"), "..")
}

///|
test "CLI inspection steps keep viewport changes explicit" {
  assert_true(
    inspect_steps("", width="874", height="402", safe_area="0, 62, 21, 62")
    is [
      {
        "safe_area": {
          "leading": 62,
          "trailing": 62,
          "top": 0,
          "bottom": 21,
          ..
        },
        ..
      },
      _,
      _,
    ],
  )
  for bad in ["0,0", "0,-1,0,0", "0,0,null,0"] {
    @test.assert_raise(() => {
      ignore(inspect_steps("", width="900", safe_area=bad))
    })
  }
  @test.assert_raise(() => ignore(inspect_steps("", safe_area="0,0,0,0")))
  assert_eq(
    source_project("folder/catalog.mbt").id,
    "org.dengui.preview.pcatalog",
  )
  assert_eq(source_project("月光.mbt").name, "月光")
  assert_eq(preview_slug("月光"), "xe69c88e58589")
  assert_true(preview_slug("a-b") != preview_slug("au2db"))
  assert_true(preview_slug("Page") != preview_slug("page"))
  let long = Array::make(72, "月").join("")
  assert_true(preview_slug(long).length() < 32)
  assert_true(preview_slug(long) != preview_slug(long + "光"))
  @test.assert_raise(() => ignore(source_project(".mbt")))
  debug_inspect(inspect_steps("").length(), content="1")
  assert_true(
    inspect_steps("", width="900", font_scale="1.5", reduce_motion=true)
    is [
      {
        "cmd": "viewport",
        "width": 900,
        "font_scale": 1.5,
        "reduce_motion": true,
        ..
      },
      { "cmd": "layout", .. },
      { "cmd": "content", .. },
    ],
  )
  let command = "{\"cmd\":\"state\"}"
  assert_true(
    inspect_steps(command, width="640", locale="zh_Hans", color_scheme="dark")
    is [{ "locale": "zh-Hans", "color_scheme": "dark", .. }, _],
  )
  @test.assert_raise(() => inspect_steps("", width="420", color_scheme="white"))
  @test.assert_raise(() => inspect_steps("", width="420", locale="wrong tag"))
  @test.assert_raise(() => inspect_steps("", locale="en"))
  assert_eq(inspect_steps(command), inspect_steps("[" + command + "]"))
  @test.assert_raise(() => inspect_steps("", width="-1"))
  @test.assert_raise(() => inspect_steps("", height="1"))
  @test.assert_raise(() => inspect_steps("", width="x"))
  @test.assert_raise(() => inspect_steps("true"))
  assert_true(inspect_steps("", explore=true) is [{ "cmd": "explore", .. }])
  assert_true(
    inspect_steps("", width="390", explore=true)
    is [{ "cmd": "viewport", "width": 390, .. }, { "cmd": "explore", .. }],
  )
  @test.assert_raise(() => inspect_steps("{\"cmd\":\"state\"}", explore=true))
}

///|
test "capture input validation and offline browser reports" {
  assert_eq(capture_dimension("", 740), 740)
  assert_eq(capture_dimension("320", 740), 320)
  for bad in ["0", "-1", "320.2", "4097", "false", "NaN"] {
    @test.assert_raise(() => ignore(capture_dimension(bad, 740)))
  }
  assert_eq(capture_taps("[\"toggle\", \"第一行\"]"), ["toggle", "第一行"])
  for bad in ["not-json", "{}", "[1]", "[\"\"]"] {
    @test.assert_raise(() => ignore(capture_taps(bad)))
  }
  assert_true(
    web_capture_report("<iframe data-du-report=\"eyJvayI6dHJ1ZX0=\"></iframe>")
    is { "ok": true, .. },
  )
  @test.assert_raise(() => ignore(web_capture_report("<iframe></iframe>")))
  @test.assert_raise(() => {
    ignore(web_capture_report("data-du-report=\"broken\""))
  })
}

///|
async test "new refuses an existing project and read rejects escaped entries" {
  let temp = @fs.tmpdir(prefix="dengui-project-test")
  defer @fs.remove(temp, recursive=true)
  let root = temp + "/demo"
  check_empty_project(root)
  @fs.mkdir(root)
  check_empty_project(root)
  @test.assert_raise_async(() => read_project(root))
  @fs.write_text(root + "/dengui.json", "!")
  @test.assert_raise_async(() => check_empty_project(root))
  @test.assert_raise_async(() => read_project(root))
  @fs.write_text(root + "/dengui.json", Json(sample_project()).stringify())
  @test.assert_raise_async(() => read_project(root))
  @fs.write_text(root + "/moon.mod", "")
  @fs.mkdir(root + "/client")
  @test.assert_raise_async(() => read_project(root))
  @fs.mkdir(temp + "/outside")
  @fs.write_text(temp + "/outside/moon.pkg", "")
  @fs.symlink(target=temp + "/outside", root + "/client/app")
  @test.assert_raise_async(() => read_project(root))
  @fs.remove(root + "/client/app")
  @fs.mkdir(root + "/client/app")
  @fs.write_text(root + "/client/app/moon.pkg", "")
  assert_eq(read_project(root).slice, "home.page-1")
  @fs.rename(root + "/moon.mod", temp + "/moon.mod")
  assert_eq(read_project(root).entry, "client/app")
  @fs.remove(root + "/client/app/moon.pkg")
  @test.assert_raise_async(() => read_project(root))
}

///|
async test "publishing checks every collision before renaming any output" {
  let dest = @fs.tmpdir(prefix="dengui-artifact-test")
  defer @fs.remove(dest, recursive=true)
  let work = dest + "/.dengui-staging"
  let out = work + "/next"
  let build = AppBuild::{
    project: sample_project(),
    root: dest,
    sdk: dest,
    out,
  }
  @fs.mkdir(out, recursive=true)
  @fs.write_text(out + "/bundle.js", "1")
  @fs.write_text(out + "/index.html", "new")
  @fs.write_text(dest + "/index.html", "user")
  @fs.write_text(dest + "/keep.txt", "extra")
  @test.assert_raise_async(() => build.publish(dest, "web"))
  assert_false(@fs.exists(dest + "/bundle.js"))
  assert_eq(@fs.read_text(dest + "/index.html"), "user")
  @fs.remove(dest + "/index.html")
  build.publish(dest, "web")
  assert_eq(@fs.read_text(dest + "/index.html"), "new")
  @fs.remove(work, recursive=true)
  @fs.mkdir(out, recursive=true)
  @fs.write_text(out + "/bundle.js", "2")
  @fs.write_text(out + "/index.html", "newer")
  @test.assert_raise_async(() => build.publish(dest, "macos"))
  build.publish(dest, "web")
  assert_eq(@fs.read_text(dest + "/keep.txt"), "extra")
  assert_eq(@fs.read_text(dest + "/bundle.js"), "2")
  assert_eq(@fs.read_text(dest + "/index.html"), "newer")
}

///|
async test "Android prefers the pinned Gradle and skips incompatible runner defaults" {
  let sdk = @fs.tmpdir(prefix="dengui-gradle-test")
  defer @fs.remove(sdk, recursive=true)
  let path = sdk + "/system"
  let home = Some(path)
  @fs.mkdir(path + "/bin", recursive=true)
  @fs.mkdir(path + "/lib")
  @fs.write_text(path + "/bin/gradle", "")
  @fs.write_text(path + "/lib/gradle-launcher-9.9.3.jar", "")
  @test.assert_raise_async(() => gradle_executable(sdk, home~, offline=true))
  let pinned = sdk + "/_build/gradle-dist/gradle-8.13/bin"
  @fs.mkdir(pinned, recursive=true)
  @fs.write_text(pinned + "/gradle", "")
  assert_eq(gradle_executable(sdk, home~, offline=true), pinned + "/gradle")
  @fs.write_text(path + "/lib/gradle-launcher-8.13.jar", "")
  assert_eq(gradle_executable(sdk, home~, offline=true), pinned + "/gradle")
  @fs.remove(pinned + "/gradle")
  assert_eq(gradle_executable(sdk, home~, offline=true), path + "/bin/gradle")
}

///|
test "Android compatibility requires every ELF LOAD segment to be aligned" {
  let header = "  LOAD  0x000000  0x000000  R E 0x4000\n"
  assert_true(android_loads_aligned(header + "  LOAD 0x00 RW 0x10000\n"))
  assert_false(android_loads_aligned(header + "  LOAD 0x00 RW 0x1000\n"))
  assert_false(android_loads_aligned(header + "  LOAD 0x00 RW bad\n"))
  assert_false(android_loads_aligned("GNU_RELRO 0x000000 R 0x1\n"))
}

///|
async test "an APK-only build can add a mapping but cannot replace a user map" {
  let dest = @fs.tmpdir(prefix="dengui-map-test")
  defer @fs.remove(dest, recursive=true)
  let work = dest + "/.dengui-staging"
  let out = work + "/next"
  let build = AppBuild::{
    project: sample_project(),
    root: dest,
    sdk: dest,
    out,
  }
  @fs.mkdir(out, recursive=true)
  @fs.write_text(out + "/a.apk", "old")
  build.publish(dest, "android-release")
  @fs.remove(work, recursive=true)
  @fs.mkdir(out, recursive=true)
  @fs.write_text(out + "/a.apk", "new")
  @fs.write_text(out + "/a.apk.mapping.txt", "r8")
  @fs.write_text(dest + "/a.apk.mapping.txt", "user")
  @test.assert_raise_async(() => build.publish(dest, "android-release"))
  assert_eq(@fs.read_text(dest + "/a.apk"), "old")
  assert_eq(@fs.read_text(dest + "/a.apk.mapping.txt"), "user")
  @fs.remove(dest + "/a.apk.mapping.txt")
  build.publish(dest, "android-release")
  assert_eq(@fs.read_text(dest + "/a.apk"), "new")
  assert_eq(@fs.read_text(dest + "/a.apk.mapping.txt"), "r8")
}

///|
test "mobile captures explicitly target available simulators" {
  let first : Json = { "state": "Booted", "udid": "A0-B1", "isAvailable": true }
  let second : Json = {
    "state": "Booted",
    "udid": "A0-C2",
    "isAvailable": true,
  }
  let devices : Json = {
    "devices": {
      "com.apple.CoreSimulator.SimRuntime.tvOS-26-0": [second],
      "com.apple.CoreSimulator.SimRuntime.iOS-26-0": [
        first,
        { "state": "Shutdown", "udid": "OFF", "isAvailable": true },
        { "state": "Booted", "udid": "STALE", "isAvailable": false },
      ],
    },
  }
  assert_eq(booted_ios(devices, ""), "A0-B1")
  assert_eq(booted_ios(devices, "a0-b1"), "A0-B1")
  for invalid in ["A0-C2", "OFF", "STALE"] {
    @test.assert_raise(() => ignore(booted_ios(devices, invalid)))
  }
  let multiple : Json = {
    "devices": {
      "com.apple.CoreSimulator.SimRuntime.iOS-26-0": [first],
      "com.apple.CoreSimulator.SimRuntime.iOS-27-0": [second],
    },
  }
  @test.assert_raise(() => ignore(booted_ios(multiple, "")))
  assert_eq(booted_ios(multiple, "a0-c2"), "A0-C2")
  assert_true(emulator_serial("emulator-5584"))
  for
    invalid in [
      "", "usb", "127.0.0.1:5555", "emulator-", "emulator-12x", "emulator-12 34",
    ] {
    assert_false(emulator_serial(invalid))
  }
}

///|
test "only a single local XCTest attachment can become a capture" {
  fn file(name : String) -> Json {
    {
      "suggestedHumanReadableName": "dengui-window_1.png",
      "exportedFileName": Json(name),
    }
  }
  let manifest : Json = [{ "attachments": [file("a.png")] }]
  assert_eq(attachment_name(manifest, "dengui-window"), "a.png")
  @test.assert_raise(() => ignore(attachment_name(manifest, "dengui-report")))
  for
    files in [
      [file("a"), file("b")],
      [file("../outside")],
      [file("")],
      [file("..\\file")],
      [file(".")],
    ] {
    let items : Json = [{ "attachments": Json(files) }]
    @test.assert_raise(() => ignore(attachment_name(items, "dengui-window")))
  }
}

///|
test "capture publication checks logical to physical pixels with device rounding" {
  let png = b"\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR\x00\x00\x04\x38\x00\x00\x09\x60...............\x00\x00\x00\x00IEND\xae\x42\x60\x82"
  assert_true(capture_png_matches(png, 411, 914, 2.625))
  assert_true(capture_png_matches(png, 540, 1200, 2))
  assert_false(capture_png_matches(png, 914, 411, 2.625))
  assert_false(capture_png_matches(png, 412, 914, 2.625))
  assert_false(capture_png_matches(png, 540, 1200, 0))
  assert_false(capture_png_matches(png[:48].to_owned(), 540, 1200, 2))
  assert_false(capture_png_matches(png[1:].to_owned(), 540, 1200, 2))
  assert_false(capture_png_matches(b"", 540, 1200, 2))
}

///|
async fn make_fake_sdk(dir : String) -> String {
  @fs.mkdir(dir + "/hosts/apple", recursive=true)
  @fs.mkdir(dir + "/hosts/android/jni", recursive=true)
  @fs.write_text(dir + "/hosts/apple/bridge.h", "")
  @fs.write_text(dir + "/hosts/android/jni/deng_jni_bridge.c", "")
  @fs.realpath(dir)
}

///|
async test "resolve_dengui_dir supports installed prefix, PATH symlinks, and home fallback" {
  let temp = @fs.tmpdir(prefix="dengui-resolve-sdk-test")
  defer @fs.remove(temp, recursive=true)
  let work = temp + "/work"
  @fs.mkdir(work)

  // 1. Standard prefix layout: <prefix>/bin/dengui + <prefix>/share/dengui
  let prefix = temp + "/opt/dengui"
  @fs.mkdir(prefix + "/bin", recursive=true)
  let exe = prefix + "/bin/dengui"
  @fs.write_text(exe, "")
  let prefix_sdk = make_fake_sdk(prefix + "/share/dengui")

  // Direct path invocation
  assert_eq(
    resolve_dengui_dir_with(work, "", None, exe, None, None),
    prefix_sdk,
  )

  // Symlink inside PATH (e.g. /opt/homebrew/bin/dengui -> Cellar/.../bin/dengui)
  let path_bin = temp + "/usr/local/bin"
  @fs.mkdir(path_bin, recursive=true)
  @fs.symlink(target=exe, path_bin + "/dengui")
  assert_eq(
    resolve_dengui_dir_with(work, "", None, "dengui", Some(path_bin), None),
    prefix_sdk,
  )

  // 2. ~/.dengui/current/share/dengui fallback when exe is standalone
  let fake_home = temp + "/home"
  let home_sdk = make_fake_sdk(fake_home + "/.dengui/current/share/dengui")
  assert_eq(
    resolve_dengui_dir_with(
      work,
      "",
      None,
      "dengui",
      Some(work),
      Some(fake_home),
    ),
    home_sdk,
  )

  // 3. Explicit --dengui-dir and DENGUI_DIR override installed layout
  let custom_sdk = make_fake_sdk(temp + "/custom")
  assert_eq(
    resolve_dengui_dir_with(work, custom_sdk, None, exe, None, Some(fake_home)),
    custom_sdk,
  )
  assert_eq(
    resolve_dengui_dir_with(
      work,
      "",
      Some(custom_sdk),
      exe,
      None,
      Some(fake_home),
    ),
    custom_sdk,
  )

  // 4. Fails cleanly when nothing matches
  @test.assert_raise_async(() => {
    ignore(resolve_dengui_dir_with(work, "", None, "dengui", Some(work), None))
  })
}
