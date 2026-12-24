import Foundation
#if os(macOS)
import AppKit
typealias DengPlatformView = NSView
#else
import UIKit
typealias DengPlatformView = UIView
#endif

@MainActor
func hostCaptureResponse(_ line: String, view: DengPlatformView?, sheet: DengPlatformView? = nil) -> String? {
  guard let data = line.data(using: .utf8),
        let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        object["cmd"] as? String == "screenshot" else { return nil }

  let requestedPath = (object["path"] as? String) ?? ""
  let path = requestedPath.isEmpty
    ? FileManager.default.temporaryDirectory.appendingPathComponent("dengui-capture.png").path
    : requestedPath

  guard let view else {
    return captureJSON(["ok": false, "error": "no capturable view"])
  }

  #if os(macOS)
  view.layoutSubtreeIfNeeded()
  guard view.bounds.width > 0, view.bounds.height > 0,
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
    return captureJSON(["ok": false, "error": "bitmap allocation failed"])
  }
  view.cacheDisplay(in: view.bounds, to: rep)
  #if DENGUI_SEMANTIC_PROBE
  if let sheet {
    sheet.layoutSubtreeIfNeeded()
    guard let parent = view.window, let child = sheet.window,
          parent.attachedSheet === child, child.contentView === sheet,
          let overlay = sheet.bitmapImageRepForCachingDisplay(in: sheet.bounds),
          let context = NSGraphicsContext(bitmapImageRep: rep)?.cgContext else {
      return captureJSON(["ok": false, "error": "cannot capture attached sheet"])
    }
    sheet.cacheDisplay(in: sheet.bounds, to: overlay)
    let target = parent.convertFromScreen(child.convertToScreen(sheet.convert(sheet.bounds, to: nil)))
    guard let image = overlay.cgImage, target.intersects(view.convert(view.bounds, to: nil)) else {
      return captureJSON(["ok": false, "error": "no visible sheet content"])
    }
    context.saveGState()
    sheet.effectiveAppearance.performAsCurrentDrawingAppearance {
      context.setFillColor(child.backgroundColor.cgColor)
      context.fill(target)
    }
    context.draw(image, in: target)
    context.restoreGState()
  }
  #endif
  guard let png = rep.representation(using: .png, properties: [:]) else {
    return captureJSON(["ok": false, "error": "png encoding failed"])
  }
  let scale = view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1
  #else
  let renderer = UIGraphicsImageRenderer(bounds: view.bounds)
  let png = renderer.pngData { _ in
    view.drawHierarchy(in: view.bounds, afterScreenUpdates: false)
  }
  let scale = view.window?.windowScene?.screen.scale ?? view.traitCollection.displayScale
  #endif

  do {
    try png.write(to: URL(fileURLWithPath: path), options: .atomic)
  } catch {
    return captureJSON(["ok": false, "error": "png write failed: \(error.localizedDescription)"])
  }

  return captureJSON([
    "ok": true,
    "kind": "view",
    "path": path,
    "width": Double(view.bounds.width),
    "height": Double(view.bounds.height),
    "scale": Double(scale),
  ])
}

private func captureJSON(_ object: [String: Any]) -> String {
  guard let data = try? JSONSerialization.data(withJSONObject: object),
        let text = String(data: data, encoding: .utf8) else {
    return "{\"ok\":false,\"error\":\"json encode failed\"}"
  }
  return text
}
