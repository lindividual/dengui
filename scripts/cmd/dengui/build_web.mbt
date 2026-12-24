///|
async fn web_artifact(
  root : String,
  pkg : String,
  release~ : Bool = true,
) -> String {
  let args : Array[String] = ["build"]
  if release {
    args.push("--release")
  }
  args.push("--target")
  args.push("js")
  args.push("--output-json")
  args.push(pkg)
  let log = run_cmd_checked("moon", args, root)
  for line in log.split("\n") {
    let item = @json.parse(line.to_owned()) catch { _ => continue }
    if item
      is {
        "$message_type": "artifact",
        "target_backend": "js",
        "path": String(path),
        ..
      } {
      return path
    }
  }
  fail("missing JS artifact for " + pkg)
}

///|
fn data_url(mime : String, data : String) -> String {
  "data:" + mime + ";base64," + @base64.encode(@utf8.encode(data))
}

///|
// Keep every ES module's public exports, including the optional row bridge.
// Work inside this build's private staging tree. Never download a tool or
// run a package installer as a side effect of building an application.
async fn minify_web(
  output : String,
  modules : Map[String, String],
  css : String,
) -> String {
  let tool = match @env.get_env_var("DENGUI_ESBUILD") {
    Some(bin) if bin != "" =>
      @lib.resolve_path(@env.current_dir().unwrap_or("."), bin)
    _ => "esbuild"
  }
  let dir = output + ".esbuild"
  @fs.mkdir(dir)
  let files = ["deng-semantic.css"]
  @fs.write_text(dir + "/deng-semantic.css", css)
  for name, source in modules {
    @fs.write_text(dir + "/" + name, source)
    files.push(name)
  }
  ignore(
    run_cmd_checked(
      tool,
      files +
      [
        "--minify", "--format=esm", "--charset=utf8", "--legal-comments=inline",
        "--log-level=warning", "--outdir=min",
      ],
      dir,
    ) catch {
      e =>
        fail(
          "Web minification requires local esbuild. Set DENGUI_ESBUILD to its path. \{e}",
        )
    },
  )
  for name, _ in modules {
    // esbuild emits .js for .mjs inputs. Keep the original module name
    // in the published files and in the offline import map.
    let emitted = if name.has_suffix(".mjs") {
      name[:name.length() - 4].to_owned() + ".js"
    } else {
      name
    }
    let text = @fs.read_text(dir + "/min/" + emitted)
    require(text.trim() != "", "empty minified module " + name)
    modules[name] = text
  }
  let style = @fs.read_text(dir + "/min/deng-semantic.css")
  require(style.trim() != "", "empty minified stylesheet")
  @fs.remove(dir, recursive=true)
  style
}

///|
// esbuild can change string delimiters. Only apply these substitutions to
// the SDK's known imports, never to arbitrary application source strings.
fn inline_module(source : String, filename : String) -> String {
  source
  .replace(old="'./\{filename}'", new="'dengui/\{filename}'")
  .replace(old="\"./\{filename}\"", new="\"dengui/\{filename}\"")
}

///|
fn inline_dependency(source : String, name : String) -> String {
  inline_module(source, name + ".js")
}

///|
fn web_app_entry_script(has_slots : Bool) -> String {
  if !has_slots {
    return (
      #|import * as bundle from './bundle.js';
      #|import { createDengCore } from './deng-core.js';
      #|import { mountSemantic } from './deng-semantic.js';
      #|
      #|const root = document.querySelector('main[data-slice]');
      #|export const core = createDengCore(bundle);
      #|export const screen = mountSemantic(root, core, root.dataset.slice);
      #|const unbind = core.startBrowser(null, {manageDocument:true});
      #|export function destroy() {
      #|  unbind();
      #|  screen.destroy();
      #|}
      #|
    )
  }
  (
    #|import * as bundle from './bundle.js';
    #|import { createDengCore } from './deng-core.js';
    #|import { mountSemantic } from './deng-semantic.js';
    #|import { renderCustomSlot } from './slots.js';
    #|
    #|const root = document.querySelector('main[data-slice]');
    #|export const core = createDengCore(bundle);
    #|export const screen = mountSemantic(root, core, root.dataset.slice, { renderCustomSlot });
    #|const unbind = core.startBrowser(null, {manageDocument:true});
    #|export function destroy() {
    #|  unbind();
    #|  screen.destroy();
    #|}
    #|
  )
}

///|
async fn AppBuild::web(
  self : AppBuild,
  capture~ : String = "",
  minify~ : Bool = false,
) -> String {
  let host = self.sdk + "/hosts/web/"
  let app = web_artifact(self.root, self.project.entry)
  let linked = self.project.linked_web == Some(true)
  let output = self.out + "/"
  @fs.mkdir(self.out, recursive=true, allow_existing=true)
  let imports : Map[String, Json] = Map([])
  let modules : Map[String, String] = {
    "bundle.js": @fs.read_text(app),
    "deng-core.js": @fs.read_text(host + "deng-core.js"),
    "deng-wire-binary.js": @fs.read_text(host + "deng-wire-binary.js"),
    "deng-semantic-protocol.generated.js": @fs.read_text(
      host + "deng-semantic-protocol.generated.js",
    ),
    "deng-keyed.js": @fs.read_text(host + "deng-keyed.js"),
    "deng-icons.js": @fs.read_text(host + "deng-icons.js"),
    "deng-graphic.js": @fs.read_text(host + "deng-graphic.js"),
    "deng-composition.js": @fs.read_text(host + "deng-composition.js"),
    "deng-navigation.mjs": @fs.read_text(host + "deng-navigation.mjs"),
    "deng-semantic-models.js": @fs.read_text(host + "deng-semantic-models.js"),
    "deng-semantic-controls.js": @fs.read_text(host + "deng-semantic-controls.js"),
    "deng-semantic.js": @fs.read_text(host + "deng-semantic.js"),
  }
  let has_slots = match self.project.web_slots {
    Some(rel) => {
      modules["slots.js"] = @fs.read_text(self.root + "/" + rel)
      true
    }
    None => false
  }
  if linked {
    require(
      modules["bundle.js"].contains("deng_web_host"),
      "linked_web requires the deng_web_host export. Update the app entry or set linked_web to false.",
    )
    // Retain the same ES module API for embedders and offline previews.
    let from = "import { deng_web_host } from './bundle.js';\n"
    modules["semantic.js"] = from +
      "export const { createSession, clearScreen, presentScreen, uiCommand, uiRowCommand, uiRowsCommand } = deng_web_host();\n"
    modules["measured.js"] = from +
      "export const { newIndex, measure, anchor, anchorAt, restore, windowFor } = deng_web_host();\n"
  } else {
    for name in ["semantic", "measured"] {
      modules[name + ".js"] = @fs.read_text(
        web_artifact(self.sdk, "hosts/web/" + name),
      )
    }
  }
  let stylesheet = @fs.read_text(host + "deng-semantic.css")
  let css = if minify {
    minify_web(output, modules, stylesheet)
  } else {
    stylesheet
  }
  for name, source in modules {
    @fs.write_text(output + name, source)
    // Relative imports have no base inside a data URL. Rewrite only the
    // framework's static imports, leaving the generated app code untouched.
    let inline = if name == "deng-semantic.js" {
      inline_dependency(source, "semantic")
      |> inline_dependency("measured")
      |> inline_dependency("deng-core")
      |> inline_dependency("deng-keyed")
      |> inline_dependency("deng-icons")
      |> inline_dependency("deng-composition")
      |> inline_dependency("deng-semantic-models")
      |> inline_dependency("deng-semantic-controls")
      |> inline_module("deng-navigation.mjs")
    } else if name == "deng-semantic-controls.js" {
      inline_dependency(source, "deng-keyed")
      |> inline_dependency("deng-icons")
      |> inline_dependency("deng-graphic")
      |> inline_dependency("deng-core")
      |> inline_dependency("deng-semantic-models")
    } else if name == "deng-semantic-models.js" {
      inline_dependency(source, "deng-composition")
    } else if name == "deng-core.js" {
      inline_dependency(source, "deng-semantic-protocol.generated")
      |> inline_dependency("deng-wire-binary")
    } else if name == "deng-wire-binary.js" {
      inline_dependency(source, "deng-semantic-protocol.generated")
    } else if name == "deng-icons.js" {
      inline_dependency(source, "deng-semantic-protocol.generated")
    } else if linked && (name == "semantic.js" || name == "measured.js") {
      inline_dependency(source, "bundle")
    } else {
      source
    }
    let key = if [
        "semantic.js", "measured.js", "deng-core.js", "deng-wire-binary.js", "deng-semantic-protocol.generated.js", "deng-keyed.js", "deng-icons.js",
        "deng-graphic.js", "deng-composition.js", "deng-navigation.mjs", "deng-semantic-models.js", "deng-semantic-controls.js",
      ].contains(name) ||
      (linked && name == "bundle.js") {
      "dengui/" + name
    } else {
      "./" + name
    }
    imports[key] = Json(data_url("text/javascript", inline))
  }
  let script = if has_slots {
    web_app_entry_script(true)
  } else {
    @fs.read_text(host + "app.js")
  }
  let inline_script = if linked {
    inline_dependency(script, "deng-core") |> inline_dependency("bundle")
  } else {
    inline_dependency(script, "deng-core")
  }
  @fs.write_text(output + "app.js", script)
  @fs.write_text(output + "deng-semantic.css", css)
  let title = escape_markup(self.project.name)
  let head =
    #|<!doctype html>
    #|<html><head>
    #|<meta charset="utf-8">
    #|<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
    #|<meta name="color-scheme" content="light dark">
    $|<title>\{title}</title>
    #|<style>body { margin: 0 }</style>
    #|
  let body =
    #|</head><body>
    $|<main data-slice="\{self.project.slice}" data-du-viewport></main>
    #|
  let end = "</body></html>\n"
  @fs.write_text(
    output + "index.html",
    head +
    "<link rel=\"modulepreload\" href=\"./bundle.js\">\n" +
    "<link rel=\"modulepreload\" href=\"./deng-semantic.js\">\n" +
    "<link rel=\"stylesheet\" href=\"./deng-semantic.css\">\n" +
    body +
    "<script type=\"module\" src=\"./app.js\"></script>\n" +
    end,
  )
  let url = data_url("text/css", css)
  let map = Json::object({ "imports": Json::object(imports) }).stringify()
  let preview = output + "preview.html"
  @fs.write_text(
    preview,
    head +
    "<link rel=\"stylesheet\" href=\"\{url}\">\n" +
    body +
    "<script type=\"importmap\">\{map}</script><script type=\"module\">\{inline_script}\n\{capture}</script>\n" +
    end,
  )
  preview
}
