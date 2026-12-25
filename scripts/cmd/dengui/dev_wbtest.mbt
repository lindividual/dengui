///|
test "classify_dev_change distinguishes ignored paths, web_slots edits, and MoonBit sources" {
  assert_true(
    classify_dev_change(
      [
        Modify("_build/native/debug/out.o"),
        Create("dist/web/bundle.js"),
        Modify(".git/index"),
        Modify(".DS_Store"),
      ],
      source_file=None,
      web_slots=Some("web/slots.js"),
    )
    is Ignore,
  )
  assert_true(
    classify_dev_change(
      [Modify("web/slots.js")],
      source_file=None,
      web_slots=Some("web/slots.js"),
    )
    is SlotsOnly,
  )
  assert_true(
    classify_dev_change(
      [Modify("web/slots.js"), Modify("wave.mbt")],
      source_file=None,
      web_slots=Some("web/slots.js"),
    )
    is Rebuild,
  )
  assert_true(
    classify_dev_change(
      [Modify("/tmp/demo/other.mbt"), Modify("/tmp/demo/hello.mbt")],
      source_file=Some("/tmp/demo/hello.mbt"),
      web_slots=None,
    )
    is Rebuild,
  )
  assert_true(
    classify_dev_change(
      [Modify("/tmp/demo/other.mbt")],
      source_file=Some("/tmp/demo/hello.mbt"),
      web_slots=None,
    )
    is Ignore,
  )
}

///|
test "dev static path helper rejects traversal and resolves MIME types" {
  assert_eq(strip_query("/bundle.js?v=3"), "/bundle.js")
  assert_eq(safe_static_name("/bundle.js?v=3"), Some("bundle.js"))
  assert_eq(safe_static_name("/../etc/passwd"), None)
  assert_eq(safe_static_name("/sub/file.js"), None)
  assert_eq(safe_static_name("/.hidden"), None)
  assert_eq(
    dev_content_type("app.mjs"),
    "application/javascript; charset=utf-8",
  )
  assert_eq(dev_content_type("deng-semantic.css"), "text/css; charset=utf-8")
  assert_eq(parse_dev_port("").to_int(), 4173)
  assert_eq(parse_dev_port("0").to_int(), 0)
  @test.assert_raise(() => ignore(parse_dev_port("70000")))
}

///|
async test "dengui dev serves app, catches compile errors in status, and hot-reloads fixed source" {
  let cwd = @env.current_dir().unwrap_or(".")
  let sdk = resolve_dengui_dir(cwd, "")
  let src_dir = @fs.realpath(@fs.tmpdir(prefix="dengui-dev-src"))
  defer @async.protect_from_cancel(() => {
    @fs.remove(src_dir, recursive=true, allow_missing=true)
  })
  let src_file = src_dir + "/hello_dev.mbt"
  let v1 =
    #|///|
    #|pub fn runtime() -> @core.Core[Int32, Int32] {
    #|  @ui.app(
    #|    init=() => @core.pure(0),
    #|    update=(delta, count) => @core.pure(count + delta),
    #|    view=(count, _) => {
    #|      @ui.ui_page("home", Literal("Hello Dev v1 \{count}"), [
    #|        @ui.stack([@ui.ui_section("sec", [Divider])]),
    #|      ])
    #|    },
    #|  )
    #|}
    #|
  @fs.write_text(src_file, v1)
  let project = source_project(src_file)
  let proj_root = @fs.realpath(@fs.tmpdir(prefix="dengui-dev-proj"))
  defer @async.protect_from_cancel(() => {
    @fs.remove(proj_root, recursive=true, allow_missing=true)
  })
  write_project(proj_root, sdk, project, Some(v1))
  let dev_out = @fs.realpath(@fs.tmpdir(prefix="dengui-dev-out"))
  defer @async.protect_from_cancel(() => {
    @fs.remove(dev_out, recursive=true, allow_missing=true)
  })
  let builder : DevBuilder = {
    root: proj_root,
    sdk,
    project,
    out: dev_out,
    source_path: Some(src_file),
    mutex: @async.Mutex(),
    semantic_js: None,
    measured_js: None,
  }
  builder.init_sdk_assets()
  let state = DevState::new(project.name, project.slice)
  perform_dev_build(builder, state)
  require(state.error is None && state.rev == 1, "initial dev build failed")

  let addr = @socket.Addr::resolve("127.0.0.1", port=(0 : Int32).to_uint16())
  let server = @http.Server(addr, reuse_addr=true)
  let url = dev_server_url("127.0.0.1", server.local_addr())

  @async.with_timeout(30000, () => {
    @async.with_task_group(group => {
      group.spawn_bg(no_wait=true, allow_failure=true, () => {
        server.run_forever(
          (req, conn) => handle_dev_request(dev_out, state, req, conn),
          allow_failure=true,
          max_connections=32,
        )
      })
      group.spawn_bg(no_wait=true, () => {
        run_dev_watcher(src_dir, builder, state)
      })

      let (r_html, b_html) = @http.get(url + "/")
      assert_eq(r_html.code, 200)
      let html = b_html.text()
      assert_true(html.contains("/__dengui/dev-client.js"))
      assert_true(html.contains("data-dengui-rev=\"1\""))
      assert_true(html.contains("data-slice=\"main\""))

      let (r_stat, b_stat) = @http.get(url + "/__dengui/status")
      assert_eq(r_stat.code, 200)
      let st0 = b_stat.json()
      assert_true(st0 is { "ok": true, "rev": 1, "building": false, .. })

      let (r_js, b_js) = @http.get(url + "/bundle.js")
      assert_eq(r_js.code, 200)
      assert_true(b_js.text().contains("Hello Dev v1"))

      let (r_bad, _) = @http.get(url + "/../secret.txt")
      assert_eq(r_bad.code, 404)

      @fs.write_text(src_file, "///|\npub fn runtime() -> Int { \"broken\" }\n")
      let mut saw_error = false
      for _ in 0..<80 {
        let (_, body) = @http.get(url + "/__dengui/status")
        if body.json()
          is { "ok": false, "building": false, "error": String(e), .. } &&
          e != "" {
          saw_error = true
          break
        }
        @async.sleep(150)
      }
      assert_true(saw_error)
      let (preview, body) = @http.get(url + "/preview.html")
      assert_eq(preview.code, 200)
      assert_true(body.text().contains("data-dengui-rev=\"1\""))

      let v2 = v1.replace(old="Hello Dev v1", new="Hello Dev v2")
      @fs.write_text(src_file, v2)
      let mut recovered = false
      for _ in 0..<80 {
        let (_, body) = @http.get(url + "/__dengui/status")
        if body.json()
          is { "ok": true, "building": false, "rev": Number(r, ..), .. } &&
          r >= 2.0 {
          recovered = true
          break
        }
        @async.sleep(150)
      }
      assert_true(recovered)
      let (_, b_js2) = @http.get(url + "/bundle.js")
      assert_true(b_js2.text().contains("Hello Dev v2"))
      let (_, index) = @http.get(url + "/index.html")
      assert_true(index.text().contains("data-dengui-rev=\"\{state.rev}\""))
    })
  })
  let hybrid = {
    ..builder,
    project: { ..project, web_slots: Some("slots.js"), },
    source_path: None,
  }
  let good_rev = state.rev
  let client = proj_root + "/client/client.mbt"
  @fs.write_text(client, v1.replace(old="Hello Dev v1", new="Hello Dev v3"))
  perform_dev_build(hybrid, state)
  assert_true(state.error is Some(_))
  assert_eq(state.rev, good_rev)
  assert_true(@fs.read_text(dev_out + "/bundle.js").contains("Hello Dev v2"))
  @fs.write_text(
    proj_root + "/slots.js",
    "export function renderCustomSlot() {}",
  )
  perform_dev_build(hybrid, state, slots_only=true)
  assert_true(state.error is None)
  assert_eq(state.rev, good_rev + 1)
  assert_true(@fs.read_text(dev_out + "/bundle.js").contains("Hello Dev v3"))
}

///|
async test "write_v3_project and DevBuilder build a V3 app with pure V3 web host assets" {
  let cwd = @env.current_dir().unwrap_or(".")
  let sdk = resolve_dengui_dir(cwd, "")
  let proj_root = @fs.realpath(@fs.tmpdir(prefix="dengui-v3-proj"))
  defer @async.protect_from_cancel(() => {
    @fs.remove(proj_root, recursive=true, allow_missing=true)
  })
  let dev_out = @fs.realpath(@fs.tmpdir(prefix="dengui-v3-dev-out"))
  defer @async.protect_from_cancel(() => {
    @fs.remove(dev_out, recursive=true, allow_missing=true)
  })
  let project : Project = {
    name: "Starter V3",
    id: "org.example.starterv3",
    entry: "app",
    slice: "main",
    arch: Some("v3"),
    linked_web: None,
    web_slots: None,
  }
  project.validate()
  write_v3_project(proj_root, sdk, project, None)
  let builder : DevBuilder = {
    root: proj_root,
    sdk,
    project,
    out: dev_out,
    source_path: None,
    mutex: @async.Mutex(),
    semantic_js: None,
    measured_js: None,
  }
  builder.init_sdk_assets()
  let state = DevState::new(project.name, project.slice, is_v3=true)
  perform_dev_build(builder, state)
  require(
    state.error is None && state.rev == 1,
    "initial V3 dev build failed: " + state.error.unwrap_or(""),
  )
  assert_true(@fs.exists(dev_out + "/deng-v3-host.js"))
  assert_true(@fs.exists(dev_out + "/deng-primitive-tree.js"))
  assert_true(@fs.exists(dev_out + "/deng-geometry-audit.js"))
  assert_false(@fs.exists(dev_out + "/deng-semantic.css"))
  let app_js = @fs.read_text(dev_out + "/app.js")
  assert_true(app_js.contains("mountV3App"))
  let html = dev_index_html(state)
  assert_true(html.contains("data-deng-v3"))
  assert_false(html.contains("deng-semantic.css"))
  let bundle = @fs.read_text(dev_out + "/bundle.js")
  assert_true(bundle.contains("v3_resolve"))
}
