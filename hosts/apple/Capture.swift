import Foundation
#if os(macOS)
import AppKit
public typealias DengPlatformView = NSView
#else
import UIKit
public typealias DengPlatformView = UIView
#endif

func hostCaptureCommandLine(_ line: String, view: DengPlatformView?) -> String? {
  guard let data = line.data(using: .utf8),
        let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        object["cmd"] as? String == "screenshot" else { return nil }

  let requestedPath = (object["path"] as? String) ?? ""
  let path = requestedPath.isEmpty ?
    FileManager.default.temporaryDirectory.appendingPathComponent("dengui-capture.png").path : requestedPath

  var result: [String: Any] = ["cmd": "host_capture_result", "capture_kind": "view"]
  if let requestId = object["request_id"] {
    result["request_id"] = requestId
  }

  guard let view else {
    result["capture_error"] = "no capturable view"
    return jsonLine(result)
  }

  #if os(macOS)
  guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
    result["capture_error"] = "bitmap allocation failed"
    return jsonLine(result)
  }
  view.cacheDisplay(in: view.bounds, to: rep)
  guard let png = rep.representation(using: .png, properties: [:]) else {
    result["capture_error"] = "png encoding failed"
    return jsonLine(result)
  }
  #else
  let renderer = UIGraphicsImageRenderer(bounds: view.bounds)
  let png = renderer.pngData { _ in
    view.drawHierarchy(in: view.bounds, afterScreenUpdates: false)
  }
  #endif

  do {
    try png.write(to: URL(fileURLWithPath: path), options: .atomic)
  } catch {
    result["capture_error"] = "png write failed"
    return jsonLine(result)
  }

  #if os(macOS)
  let scale = view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1
  #else
  let scale = view.window?.screen.scale ?? UIScreen.main.scale
  #endif
  result["path"] = path
  result["width"] = Double(view.bounds.width)
  result["height"] = Double(view.bounds.height)
  result["scale"] = Double(scale)
  return jsonLine(result)
}

private func jsonLine(_ object: [String: Any]) -> String? {
  guard let data = try? JSONSerialization.data(withJSONObject: object) else { return nil }
  return String(data: data, encoding: .utf8)
}

#if os(macOS)
func firstCaptureView() -> DengPlatformView? {
  NSApplication.shared.windows.first?.contentView
}
#else
func firstCaptureView() -> DengPlatformView? {
  let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
  for scene in scenes {
    if let window = scene.windows.first(where: { $0.isKeyWindow }) { return window }
    if let window = scene.windows.first { return window }
  }
  return nil
}
#endif
