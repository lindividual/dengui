import CoreGraphics
import Foundation

// Validation-only macOS input helper. It posts one real left-mouse click at a
// screen coordinate supplied by host_validate; host_validate uses accessibility
// and native_layout geometry to choose the target. This file is never linked
// into a product host.
if CommandLine.arguments.count != 3 {
  FileHandle.standardError.write("usage: macos-click <x> <y>\n".data(using: .utf8)!)
  exit(2)
}
guard let x = Double(CommandLine.arguments[1]),
      let y = Double(CommandLine.arguments[2]) else {
  FileHandle.standardError.write("error: x/y must be numeric\n".data(using: .utf8)!)
  exit(2)
}
let point = CGPoint(x: x, y: y)
if let move = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left) {
  move.post(tap: .cghidEventTap)
}
usleep(50_000)
if let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left) {
  down.post(tap: .cghidEventTap)
}
usleep(50_000)
if let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left) {
  up.post(tap: .cghidEventTap)
}
