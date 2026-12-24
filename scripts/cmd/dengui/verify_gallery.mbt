///|
fn window_card(
  item : WindowCase,
  image : Captured,
  file : String,
  issues : Array[String],
) -> String raise {
  guard Json::object(image.fields)
    is {
      "width": Number(w, ..),
      "height": Number(h, ..),
      "scale": Number(scale, ..),
      ..
    } else {
    fail("missing window dimensions")
  }
  let target = match item.spec.target {
    "web" => "Web"
    "ios" => "iOS"
    "macos" => "macOS"
    _ => "Android"
  }
  let status = if issues.is_empty() {
    "<small>Passed</small>"
  } else {
    "<small class=\"fail\">Failed</small>"
  }
  let theme = if item.spec.options.dark { "Dark" } else { "Light" }
  let tag = if item.spec.options.locale == "" {
    ""
  } else {
    " · " + escape_markup(item.spec.options.locale)
  }
  let direction = if image.fields.get("rtl") == Some(Json(true)) {
    " · RTL"
  } else {
    ""
  }
  let name = escape_markup(item.name)
  let preferences : Array[String] = []
  if image.fields.get("font_scale") is Some(Number(font, ..)) &&
    (item.spec.options.font_scale is Some(_) || (font - 1).abs() > 0.001) {
    preferences.push("Text \{(font * 100 + 0.5).to_int()}%")
  }
  if image.fields.get("reduce_motion") == Some(Json(true)) {
    preferences.push("Reduced motion")
  }
  let settings = if preferences.is_empty() {
    ""
  } else {
    "<span>" + preferences.join(" · ") + "</span>"
  }
  let phase = if image.fields.get("sheet") is Some(String(id)) {
    (if image.fields.get("split") == Some(Json(true)) {
      "Split"
    } else {
      "Sheet"
    }) +
    " · " +
    escape_markup(id)
  } else {
    "Page"
  }
  let ratio = w / h
  let style = if w > h { "wide" } else { "compact" }
  let bounds = StringBuilder()
  let ids = []
  for frame in image.frames {
    let title = escape_markup(frame.id) +
      (if frame.enabled { "" } else { " (disabled)" })
    let box = "left:\{frame.x*100/w}%;top:\{frame.y*100/h}%;width:\{frame.width*100/w}%;height:\{frame.height*100/h}%"
    bounds.write_string(
      "<i class=\"bounds\" title=\"\{title}\" style=\"\{box}\"></i>",
    )
    ids.push(title)
  }
  let errors = issues
    .map(s => "<p class=\"fail\">" + escape_markup(s) + "</p>")
    .join("")
  let taps = escape_markup(item.spec.options.taps.join(" → "))
  let actions = if taps == "" { "" } else { "<code>Tap \{taps}</code>" }
  fn count(n : Int32, what : String) -> String {
    "\{n} " + what + (if n == 1 { "" } else { "s" })
  }
  let controls = count(ids.length(), "control")
  let actions_count = count(item.spec.options.taps.length(), "tap")
  (
    $|<article class="\{style}">
    $|<div class="title"><b>\{target}</b><span>\{name}</span>\{status}</div>
    $|<figure><a class="frame" href="\{file}" style="--ratio:\{ratio}">
    $|<img src="\{file}" alt="\{target} · \{name}">\{bounds.to_string()}</a></figure>
    $|\{errors}
    $|<footer><span>\{w} × \{h} · \{scale}×</span><span>\{theme}\{tag}\{direction}</span>\{settings}</footer>
    $|<details><summary>\{phase} · \{controls} · \{actions_count}</summary>
    $|<code>\{ids.join(" · ")}</code>\{actions}</details></article>
  )
}

///|
fn render_failure_card(item : WindowCase, issue : String) -> String {
  let name = escape_markup(item.name)
  let target = escape_markup(item.spec.target)
  let reason = escape_markup(issue)
  (
    #|<article>
    $|<div class="title"><b>\{target}</b><span>\{name}</span><small class="fail">No image</small></div>
    $|<p class="fail">\{reason}</p>
    $|<footer><code>--only \{name}</code></footer></article>
  )
}

///|
fn window_gallery(
  title : String,
  css : String,
  cards : Array[String],
  failed : Int32,
) -> String {
  let name = escape_markup(title)
  let count = cards.length()
  let klass = if failed == 0 { "count" } else { "count fail" }
  (
    #|<!doctype html>
    #|<html lang="en"><head><meta charset="utf-8">
    #|<meta name="viewport" content="width=device-width,initial-scale=1">
    #|<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src 'self' file:; style-src 'unsafe-inline'; base-uri 'none'">
    $|<title>\{name} · dengui</title><style>\{css}</style></head>
    #|<body><header><div class="brand">dengui <span>Window checks</span></div>
    #|<nav><label><input type="checkbox">Show controls</label><a href="report.json">View JSON</a></nav></header>
    $|<hgroup><h1>\{name}</h1><span class="\{klass}">\{count-failed} of \{count} passed</span></hgroup>
    $|<main>\{cards.join("\n")}</main></body></html>
  )
}
