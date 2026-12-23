///|
/// Native iOS XCFramework, iOS Simulator, and Android NDK builders supporting both
/// in-repo demos and external MoonBit project directories (`--core`, `--entry`, `--out`, `--dengui-dir`).

///|
async fn is_dengui_root(dir : String) -> Bool {
  @fs.exists(@lib.join_path(dir, "hosts/apple/bridge.h")) &&
  @fs.exists(@lib.join_path(dir, "hosts/android/jni/deng_jni_bridge.c"))
}

///|
async fn has_moon_mod(dir : String) -> Bool {
  @fs.exists(@lib.join_path(dir, "moon.mod")) ||
  @fs.exists(@lib.join_path(dir, "moon.mod.json"))
}

///|
async fn resolve_executable_path(
  cwd : String,
  argv0 : String,
  path_env : String?,
) -> String? {
  if argv0 == "" {
    return None
  }
  if argv0.contains("/") {
    let resolved = @lib.resolve_path(cwd, argv0)
    if @fs.exists(resolved) {
      let real = @fs.realpath(resolved) catch { _ => resolved }
      return Some(real)
    }
    return Some(resolved)
  }
  match path_env {
    Some(paths) if paths != "" =>
      for raw_dir in paths.split(":") {
        let dir = raw_dir.to_owned()
        if dir == "" {
          continue
        }
        let candidate = @lib.join_path(@lib.resolve_path(cwd, dir), argv0)
        if @fs.exists(candidate) {
          let kind = @fs.kind(candidate) catch { _ => continue }
          if kind is Regular {
            let real = @fs.realpath(candidate) catch { _ => candidate }
            return Some(real)
          }
        }
      }
    _ => ()
  }
  None
}

///|
async fn probe_dengui_from_exe(exe_path : String) -> String? {
  let exe_dir = @lib.dir_name(exe_path)
  let parent_dir = @lib.dir_name(exe_dir)
  for
    candidate in [
      @lib.join_path(parent_dir, "share/dengui"),
      @lib.join_path(exe_dir, "share/dengui"),
    ] {
    if is_dengui_root(candidate) {
      return Some(@fs.realpath(candidate))
    }
  }
  let mut probe = exe_dir
  for _ in 0..<8 {
    if is_dengui_root(probe) {
      return Some(@fs.realpath(probe))
    }
    let parent = @lib.dir_name(probe)
    if parent == probe {
      break
    }
    probe = parent
  }
  None
}

///|
async fn resolve_dengui_dir_with(
  cwd : String,
  explicit : String,
  env_dir : String?,
  argv0 : String,
  path_env : String?,
  home_dir : String?,
) -> String {
  if explicit != "" {
    let candidate = @lib.resolve_path(cwd, explicit)
    require(
      is_dengui_root(candidate),
      "invalid --dengui-dir '\{candidate}': missing hosts/apple/bridge.h or hosts/android/jni/deng_jni_bridge.c",
    )
    return @fs.realpath(candidate)
  }
  match env_dir {
    Some(dir) if dir != "" => {
      let candidate = @lib.resolve_path(cwd, dir)
      if is_dengui_root(candidate) {
        return @fs.realpath(candidate)
      }
    }
    _ => ()
  }
  if is_dengui_root(cwd) {
    return @fs.realpath(cwd)
  }
  match resolve_executable_path(cwd, argv0, path_env) {
    Some(exe_path) =>
      match probe_dengui_from_exe(exe_path) {
        Some(found) => return found
        None => ()
      }
    None => ()
  }
  match home_dir {
    Some(home) if home != "" =>
      for
        rel in [".dengui/current/share/dengui", ".dengui/current"] {
        let candidate = @lib.join_path(home, rel)
        if is_dengui_root(candidate) {
          return @fs.realpath(candidate)
        }
      }
    _ => ()
  }
  fail(
    "could not locate dengui SDK; pass --dengui-dir <path>, set DENGUI_DIR, or install under <prefix>/share/dengui or ~/.dengui/current",
  )
}

///|
async fn resolve_dengui_dir(cwd : String, explicit : String) -> String {
  let args = @env.args()
  let argv0 = if args.length() > 0 { args[0] } else { "" }
  resolve_dengui_dir_with(
    cwd,
    explicit,
    @env.get_env_var("DENGUI_DIR"),
    argv0,
    @env.get_env_var("PATH"),
    @env.get_env_var("HOME"),
  )
}

///|
async fn resolve_core_dir(
  cwd : String,
  explicit_core : String,
  dengui_dir : String,
) -> String {
  let candidate = if explicit_core != "" {
    @lib.resolve_path(cwd, explicit_core)
  } else if has_moon_mod(cwd) {
    cwd
  } else {
    dengui_dir
  }
  require(
    has_moon_mod(candidate),
    "invalid --core '\{candidate}': missing moon.mod",
  )
  @fs.realpath(candidate)
}

///|
async fn resolve_entry_rel(
  cwd : String,
  core_dir : String,
  explicit_entry : String,
  dengui_dir : String,
) -> String {
  let raw = if explicit_entry != "" {
    explicit_entry
  } else if core_dir == dengui_dir {
    "demos/todo/app"
  } else {
    "app"
  }
  let direct = @lib.join_path(core_dir, raw)
  let rel = if !raw.has_prefix("/") &&
    @fs.exists(@lib.join_path(direct, "moon.pkg")) {
    @lib.normalize_path(raw)
  } else {
    let abs = @fs.realpath(@lib.resolve_path(cwd, raw)) catch {
      _ => fail("entry package not found: \{raw}")
    }
    match @lib.relative_subpath(core_dir, abs) {
      Some(r) => r
      None => fail("entry '\{raw}' must reside inside --core '\{core_dir}'")
    }
  }
  let pkg_dir = @lib.join_path(core_dir, rel)
  require(
    @fs.exists(@lib.join_path(pkg_dir, "moon.pkg")),
    "entry must be a MoonBit package directory containing moon.pkg: \{pkg_dir}",
  )
  rel
}

///|
async fn run_cmd_checked(
  program : String,
  args : Array[String],
  cwd : String,
  extra_env~ : Map[String, String] = {},
) -> String {
  let res = @process.run(
    program,
    args,
    cwd~,
    extra_env~,
    stdout=Collect,
    stderr=Inherit,
    accepted_exit_code=fn(_) { true },
  )
  if res.exit_code != 0 {
    fail("command failed (exit \{res.exit_code}): \{program} " + args.join(" "))
  }
  res.stdout_text()
}

///|
async fn collect_files_with_suffix(
  dir : String,
  suffix : String,
) -> Array[String] {
  let out : Array[String] = []
  if !@fs.exists(dir) {
    return out
  }
  let entries = @fs.readdir(dir, sort=true)
  for name in entries {
    if name.has_suffix(suffix) {
      out.push(@lib.join_path(dir, name))
    }
  }
  out
}

///|
fn android_sdk_candidates() -> Array[String] {
  let sdk_candidates : Array[String] = []
  for key in ["ANDROID_HOME", "ANDROID_SDK_ROOT"] {
    match @env.get_env_var(key) {
      Some(p) if p != "" => sdk_candidates.push(p)
      _ => ()
    }
  }
  match @env.get_env_var("HOME") {
    Some(home) => {
      sdk_candidates.push(@lib.join_path(home, "Library/Android/sdk"))
      sdk_candidates.push(@lib.join_path(home, "Android/Sdk"))
    }
    None => ()
  }
  sdk_candidates
}

///|
async fn find_android_ndk() -> String {
  match @env.get_env_var("ANDROID_NDK_HOME") {
    Some(p) if p != "" && @fs.exists(p) => return p
    _ => ()
  }
  for sdk in android_sdk_candidates() {
    let preferred = @lib.join_path(sdk, "ndk/27.2.12479018")
    if @fs.exists(preferred) {
      return preferred
    }
    let ndk_root = @lib.join_path(sdk, "ndk")
    if @fs.exists(ndk_root) {
      let versions = @fs.readdir(ndk_root, sort=true)
      if versions.length() > 0 {
        return @lib.join_path(ndk_root, versions[versions.length() - 1])
      }
    }
  }
  fail(
    "Android NDK not found; set ANDROID_NDK_HOME or ANDROID_HOME with an installed NDK",
  )
}

///|
async fn find_ndk_host_tag(ndk : String) -> String {
  for candidate in ["darwin-arm64", "darwin-x86_64", "linux-x86_64"] {
    let probe = @lib.join_path(ndk, "toolchains/llvm/prebuilt/" + candidate)
    if @fs.exists(probe) {
      return candidate
    }
  }
  fail("Android NDK LLVM prebuilt toolchain not found under \{ndk}")
}

///|
async fn build_ios_slice(
  sdk_kind : String,
  core_dir : String,
  entry_rel : String,
  generated_entry_dir : String,
  generated_entry_rel : String,
  imports : Array[String],
  target_files : Array[String],
  dengui_dir : String,
  moon_home : String,
) -> String {
  let (sdk_name, target, min_flag) = if sdk_kind == "simulator" {
    (
      "iphonesimulator", "arm64-apple-ios17.0-simulator", "-mios-simulator-version-min=17.0",
    )
  } else {
    ("iphoneos", "arm64-apple-ios17.0", "-miphoneos-version-min=17.0")
  }
  let sdk_path = run_cmd_checked(
      "xcrun",
      ["--sdk", sdk_name, "--show-sdk-path"],
      core_dir,
    )
    .trim()
    .to_owned()

  let pkg_text = @lib.render_ios_xcf_moon_pkg(
    imports, target, sdk_path, min_flag, target_files,
  )
  @fs.write_text(@lib.join_path(generated_entry_dir, "moon.pkg"), pkg_text)

  let build_root = @lib.join_path(core_dir, "_build/dengui-ios-xcf-" + sdk_kind)
  let moon_target = @lib.join_path(build_root, "moonbit")
  let moon_log = @lib.join_path(build_root, "moon-build.log")
  @fs.remove(build_root, recursive=true, allow_missing=true)
  @fs.mkdir(build_root, recursive=true, allow_existing=true)

  let log_text = run_cmd_checked(
    "moon",
    [
      "build", "-q", "--target", "native", "--release", "--target-dir", moon_target,
      "--output-json", generated_entry_rel,
    ],
    core_dir,
  )
  @fs.write_text(moon_log, log_text)

  let artifact_archive = match
    @lib.parse_native_artifact_from_moon_log(log_text) {
    Some(p) => p
    None => fail("moon build did not report a native artifact for \{entry_rel}")
  }
  let link_dir = @lib.join_path(
    @lib.dir_name(artifact_archive),
    "__moonbit_link_core__",
  )
  let link_objs = collect_files_with_suffix(link_dir, ".o")
  require(link_objs.length() > 0, "link object not found at \{link_dir}")

  let rtsrc = @lib.join_path(moon_home, "lib/runtime")
  let rt_include = @lib.join_path(moon_home, "include")
  let rtstubs = @lib.join_path(dengui_dir, "hosts/ios/rtstubs")
  let rtbuild = @lib.join_path(build_root, "runtime")
  @fs.mkdir(rtbuild, recursive=true, allow_existing=true)

  let rtfiles = [
    "runtime.c", "utf.c", "stdio.c", "sync_io.c", "c_buffer.c", "env.c", "dir.c",
    "fs.c", "signal.c", "tty.c", "event_bus.c", "fd_util.c", "io_unix.c", "kqueue.c",
    "watch_kqueue.c", "backtrace.c",
  ]
  let rt_objs : Array[String] = []
  for f in rtfiles {
    let stem = f[:f.length() - 2].to_owned()
    let obj = @lib.join_path(rtbuild, stem + ".o")
    ignore(
      run_cmd_checked(
        "xcrun",
        [
          "--sdk",
          sdk_name,
          "clang",
          "-c",
          @lib.join_path(rtsrc, f),
          "-o",
          obj,
          "-target",
          target,
          "-isysroot",
          sdk_path,
          min_flag,
          "-I" + rt_include,
          "-I" + rtstubs,
          "-O2",
          "-fPIC",
        ],
        core_dir,
      ),
    )
    rt_objs.push(obj)
  }
  for stub in ["backtrace_stub.c", "mimalloc_shim.c"] {
    let stem = stub[:stub.length() - 2].to_owned()
    let obj = @lib.join_path(rtbuild, stem + ".o")
    ignore(
      run_cmd_checked(
        "xcrun",
        [
          "--sdk",
          sdk_name,
          "clang",
          "-c",
          @lib.join_path(rtstubs, stub),
          "-o",
          obj,
          "-target",
          target,
          "-isysroot",
          sdk_path,
          min_flag,
          "-O2",
        ],
        core_dir,
      ),
    )
    rt_objs.push(obj)
  }

  let slice_lib = @lib.join_path(build_root, "libdengui_core.a")
  let libtool_args : Array[String] = ["-static", "-o", slice_lib]
  for obj in link_objs {
    libtool_args.push(obj)
  }
  for obj in rt_objs {
    libtool_args.push(obj)
  }
  ignore(run_cmd_checked("libtool", libtool_args, core_dir))
  slice_lib
}

///|
async fn run_build_xcframework(
  cwd : String,
  matches : @argparse.Matches,
  include_device : Bool,
) -> Unit {
  let dengui_dir = resolve_dengui_dir(cwd, opt_value(matches, "dengui-dir"))
  let core_dir = resolve_core_dir(cwd, opt_value(matches, "core"), dengui_dir)
  let entry_rel = resolve_entry_rel(
    cwd,
    core_dir,
    opt_value(matches, "entry"),
    dengui_dir,
  )
  let out_raw = opt_value(matches, "out")
  let out_dir = @lib.resolve_path(
    cwd,
    if out_raw == "" {
      "dist/ios"
    } else {
      out_raw
    },
  )
  let kinds = if include_device {
    ["simulator", "device"]
  } else {
    ["simulator"]
  }
  let libs = ios_archives(core_dir, entry_rel, dengui_dir, kinds)
  let headers_dir = @lib.join_path(core_dir, "_build/dengui-ios-xcf-headers")
  @fs.remove(headers_dir, recursive=true, allow_missing=true)
  @fs.mkdir(headers_dir, recursive=true, allow_existing=true)
  let bridge_h = @fs.read_text(
    @lib.join_path(dengui_dir, "hosts/apple/bridge.h"),
  )
  @fs.write_text(@lib.join_path(headers_dir, "bridge.h"), bridge_h)
  @fs.write_text(
    @lib.join_path(headers_dir, "module.modulemap"),
    "module DenguiCore {\n  header \"bridge.h\"\n  export *\n}\n",
  )
  let xcf_args : Array[String] = ["-create-xcframework"]
  for lib in libs {
    xcf_args.append(["-library", lib, "-headers", headers_dir])
  }
  @fs.mkdir(out_dir, recursive=true, allow_existing=true)
  let xcf_out = @lib.join_path(out_dir, "DenguiCore.xcframework")
  @fs.remove(xcf_out, recursive=true, allow_missing=true)
  xcf_args.push("-output")
  xcf_args.push(xcf_out)
  ignore(run_cmd_checked("xcodebuild", xcf_args, core_dir))
  println("built: \{xcf_out}")
}

///|
async fn ios_archives(
  core_dir : String,
  entry_rel : String,
  dengui_dir : String,
  kinds : Array[String],
) -> Array[String] {
  let home = match @env.get_env_var("HOME") {
    Some(h) if h != "" => h
    _ => fail("HOME environment variable is required")
  }
  let moon_home = match @env.get_env_var("MOON_HOME") {
    Some(m) if m != "" => m
    _ => @lib.join_path(home, ".moon")
  }

  let entry_abs = @lib.join_path(core_dir, entry_rel)
  let entry_pkg_text = @fs.read_text(@lib.join_path(entry_abs, "moon.pkg"))
  let imports = @lib.parse_moon_pkg_imports(entry_pkg_text)
  require(imports.length() > 0, "entry \{entry_abs}/moon.pkg has no imports")

  let mbt_files : Array[String] = []
  for name in @fs.readdir(entry_abs, sort=true) {
    if name.has_suffix(".mbt") &&
      !name.has_suffix("_test.mbt") &&
      !name.has_suffix("_wbtest.mbt") {
      mbt_files.push(name)
    }
  }
  require(mbt_files.length() > 0, "no .mbt source files found in \{entry_abs}")

  let stamp = @env.now().to_string()
  let entry_parent = @lib.dir_name(entry_abs)
  let generated_entry_dir = @lib.join_path(
    entry_parent,
    "dengui_ios_xcf_" + stamp,
  )
  let generated_entry_rel = match
    @lib.relative_subpath(core_dir, generated_entry_dir) {
    Some(r) => r
    None => fail("failed to compute relative entry path")
  }
  @fs.mkdir(generated_entry_dir)
  defer @fs.remove(generated_entry_dir, recursive=true, allow_missing=true)

  for name in mbt_files {
    let src_text = @fs.read_text(@lib.join_path(entry_abs, name))
    @fs.write_text(@lib.join_path(generated_entry_dir, name), src_text)
  }

  let libs = []
  for kind in kinds {
    libs.push(
      build_ios_slice(
        kind, core_dir, entry_rel, generated_entry_dir, generated_entry_rel, imports,
        mbt_files, dengui_dir, moon_home,
      ),
    )
  }
  libs
}

///|
async fn run_build_android_ndk(
  cwd : String,
  matches : @argparse.Matches,
) -> Unit {
  let dengui_dir = resolve_dengui_dir(cwd, opt_value(matches, "dengui-dir"))
  let core_dir = resolve_core_dir(cwd, opt_value(matches, "core"), dengui_dir)
  let entry_rel = resolve_entry_rel(
    cwd,
    core_dir,
    opt_value(matches, "entry"),
    dengui_dir,
  )
  let out_raw = opt_value(matches, "out")
  let out_dir = @lib.resolve_path(
    cwd,
    if out_raw == "" {
      "dist/android/jniLibs"
    } else {
      out_raw
    },
  )
  android_libraries(
    core_dir,
    entry_rel,
    dengui_dir,
    out_dir,
    android_abis(matches),
    flag_set(matches, "release"),
    verbose=true,
  )
}

///|
fn android_abis(matches : @argparse.Matches) -> Array[String] raise {
  let abi_opt = opt_value(matches, "abi")
  let raw = if abi_opt == "" {
    @env.get_env_var("ABI").unwrap_or("arm64-v8a")
  } else {
    abi_opt
  }
  let abis = @lib.parse_abi_list(raw)
  for abi in abis {
    require(
      @lib.android_abi_triple(abi) is Some(_),
      "unsupported Android ABI '\{abi}' (use arm64-v8a|x86_64|armeabi-v7a)",
    )
  }
  abis
}

///|
async fn android_libraries(
  core_dir : String,
  entry_rel : String,
  dengui_dir : String,
  out_dir : String,
  abis : Array[String],
  release_mode : Bool,
  symbols? : String,
  verbose~ : Bool = false,
) -> Unit {
  let api = "28"
  let ndk = find_android_ndk()
  let host_tag = find_ndk_host_tag(ndk)
  let toolchain = @lib.join_path(ndk, "toolchains/llvm/prebuilt/" + host_tag)
  let ar_bin = @lib.join_path(toolchain, "bin/llvm-ar")
  let jni_c = @lib.join_path(dengui_dir, "hosts/android/jni/deng_jni_bridge.c")
  let flags = @lib.join_path(dengui_dir, "hosts/android/jni/clang-link.flags")

  for abi in abis {
    let triple = match @lib.android_abi_triple(abi) {
      Some(t) => t
      None =>
        fail(
          "unsupported Android ABI '\{abi}' (use arm64-v8a|x86_64|armeabi-v7a)",
        )
    }
    let clang = @lib.join_path(toolchain, "bin/" + triple + api + "-clang")
    let build_out = @lib.join_path(core_dir, "_build/dengui-android-" + abi)
    let obj_dir = @lib.join_path(build_out, "obj")
    let moon_target = @lib.join_path(build_out, "moon")
    let moon_log = @lib.join_path(build_out, "moon-build.log")
    @fs.remove(build_out, recursive=true, allow_missing=true)
    @fs.mkdir(obj_dir, recursive=true, allow_existing=true)
    @fs.mkdir(moon_target, recursive=true, allow_existing=true)

    let ccwrap = @lib.join_path(build_out, "android-clang")
    let clang_bin = @lib.join_path(toolchain, "bin/clang")
    let ccwrap_text = "#!/bin/sh\nexec \"\{clang_bin}\" --target=\"\{triple}\{api}\" -fPIC \"$@\"\n"
    @fs.write_text(ccwrap, ccwrap_text)
    @fs.chmod(ccwrap, 0o755)

    if verbose {
      println("== moon build (android \{abi}: \{entry_rel}) ==")
    }
    let moon_args : Array[String] = [
      "build", "-q", "--target", "native", "--target-dir", moon_target, "--output-json",
    ]
    if release_mode {
      moon_args.push("--release")
    }
    moon_args.push(entry_rel)

    let log_text = run_cmd_checked("moon", moon_args, core_dir, extra_env={
      "MOON_CC": ccwrap,
      "MOON_AR": ar_bin,
    })
    @fs.write_text(moon_log, log_text)

    let artifact_archive = match
      @lib.parse_native_artifact_from_moon_log(log_text) {
      Some(p) => p
      None =>
        fail("moon build did not report a native artifact for \{entry_rel}")
    }
    let link_dir = @lib.join_path(
      @lib.dir_name(artifact_archive),
      "__moonbit_link_core__",
    )
    let link_objs = collect_files_with_suffix(link_dir, ".o")
    require(link_objs.length() > 0, "link objects not found at \{link_dir}")

    let build_type = if release_mode { "release" } else { "debug" }
    let build_root = @lib.join_path(
      moon_target,
      "native/" + build_type + "/build",
    )
    let rt_a = @lib.join_path(build_root, "libruntime.a")
    if !@fs.exists(rt_a) {
      let ar_args : Array[String] = ["rcs", rt_a]
      for name in @fs.readdir(build_root, sort=true) {
        if name.has_prefix("runtime-") && name.has_suffix(".o") {
          ar_args.push(@lib.join_path(build_root, name))
        }
      }
      require(
        ar_args.length() > 2,
        "runtime objects not found in \{build_root}",
      )
      ignore(run_cmd_checked(ar_bin, ar_args, core_dir))
    }

    let dep_as : Array[String] = []
    @fs.walk(build_root, fn(dir, names) {
      for name in names {
        if name.has_suffix(".a") && name != "libruntime.a" {
          dep_as.push(@lib.join_path(dir, name))
        }
      }
    })

    let jni_obj = @lib.join_path(obj_dir, "deng_jni_bridge.o")
    ignore(
      run_cmd_checked(
        clang,
        ["-fPIC", "-O2", "-c", jni_c, "-o", jni_obj],
        core_dir,
      ),
    )

    let abi_out = @lib.join_path(out_dir, abi)
    @fs.mkdir(abi_out, recursive=true, allow_existing=true)
    let so_path = @lib.join_path(abi_out, "libdeng_core.so")
    if verbose {
      println("== linking \{so_path} ==")
    }
    let linked = match symbols {
      None => so_path
      Some(dir) => {
        @fs.mkdir(dir + "/" + abi, recursive=true, allow_existing=true)
        dir + "/" + abi + "/libdeng_core.so"
      }
    }
    let link_args : Array[String] = [
      "-shared",
      "-O2",
      "@" + flags,
      "-o",
      linked,
      jni_obj,
    ]
    for obj in link_objs {
      link_args.push(obj)
    }
    link_args.push("-Wl,--start-group")
    for a in dep_as {
      link_args.push(a)
    }
    link_args.push(rt_a)
    link_args.push("-Wl,--end-group")
    link_args.push("-llog")
    link_args.push("-ldl")
    link_args.push("-lm")
    ignore(run_cmd_checked(clang, link_args, core_dir))
    if symbols is Some(_) {
      ignore(
        run_cmd_checked(
          toolchain + "/bin/llvm-strip",
          ["--strip-unneeded", "-o", so_path, linked],
          core_dir,
        ),
      )
    }
    let headers = run_cmd_checked(
      toolchain + "/bin/llvm-readelf",
      ["-lW", so_path],
      core_dir,
    )
    require(
      android_loads_aligned(headers),
      "ELF load alignment below 16 KiB in " + so_path,
    )
    if verbose {
      println("built: \{so_path}")
    }
  }
}
