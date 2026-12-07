import CoreText
import QuartzCore
import CoreFoundation
import AppKit

// MoonBit string objects carry an 8-byte header (rc, meta) before the data;
// meta is the length in UTF-16 units for array-kind objects.
func moonbitStringLen(_ ptr: UnsafePointer<UInt16>) -> Int {
  let meta = UnsafeRawPointer(ptr).advanced(by: -8).load(fromByteOffset: 4, as: UInt32.self)
  return Int(meta)
}

// Text measurement for the framework's layout engine.
// Protocol: width×64 fixed-point in high 32 bits, height×64 in low 32.
//
// Measure uses the exact same font and wrapping API as the painter
// (NSFont + NSString.boundingRect with line-fragment origin). That is
// the whole point: wherever measure and paint could disagree, layout
// breaks — so they share one code path by construction.
@_cdecl("deng_measure_text")
public func deng_measure_text(
  _ textPtr: UnsafePointer<UInt16>,
  _ size: Double,
  _ bold: Int32,
  _ maxW: Double
) -> Int64 {
  let len = moonbitStringLen(textPtr)
  let string = len > 0 ? String(utf16CodeUnits: textPtr, count: len) : ""
  let (w, h) = measureText(string, size: size, bold: bold != 0, maxW: maxW)
  return pack(w: w, h: h)
}

private func pack(w: Double, h: Double) -> Int64 {
  // round up, never down: a measure that errs small causes wrapping
  // and clipping downstream, a measure that errs big is invisible slack
  let wi = Int64((w * 64).rounded(.up)) & 0xffffffff
  let hi = Int64((h * 64).rounded(.up)) & 0xffffffff
  return (wi << 32) | hi
}

private func measureText(_ text: String, size: Double, bold: Bool, maxW: Double) -> (Double, Double) {
  let weight: NSFont.Weight = bold ? .semibold : .regular
  let font = NSFont.systemFont(ofSize: size, weight: weight)
  let attrs: [NSAttributedString.Key: Any] = [.font: font]
  let constraint = NSSize(
    width: maxW > 0 && maxW < 100000 ? maxW : .greatestFiniteMagnitude,
    height: .greatestFiniteMagnitude
  )
  let measuree = text.isEmpty ? " " : text
  let rect = (measuree as NSString).boundingRect(
    with: constraint,
    options: [.usesLineFragmentOrigin, .usesFontLeading],
    attributes: attrs
  )
  let w = text.isEmpty ? 0 : Double(rect.width)
  return (w, Double(rect.height))
}

// Presentation-clock implementation for the paint probe's repaint
// observability, overriding the weak monotonic fallback in shell's
// measure_stub.c. CACurrentMediaTime is the mach timebase — the same
// domain the audio service schedules in, so probe timestamps and audio
// positions are directly comparable.
@_cdecl("deng_paint_clock_ns")
public func deng_paint_clock_ns() -> Int64 {
  Int64((CACurrentMediaTime() * 1_000_000_000).rounded(.down))
}
