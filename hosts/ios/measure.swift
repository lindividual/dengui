import UIKit

// Text measurement for the framework's layout engine, iOS edition.
// Same contract and same discipline as the macOS shell: measure and
// paint share one API (UIFont + NSString.boundingRect), so they can
// never disagree about where a line wraps.

func moonbitStringLen(_ ptr: UnsafePointer<UInt16>) -> Int {
  let meta = UnsafeRawPointer(ptr).advanced(by: -8).load(fromByteOffset: 4, as: UInt32.self)
  return Int(meta)
}

@_cdecl("deng_measure_text")
public func deng_measure_text(
  _ textPtr: UnsafePointer<UInt16>,
  _ size: Double,
  _ bold: Int32,
  _ maxW: Double
) -> Int64 {
  let len = moonbitStringLen(textPtr)
  let string = len > 0 ? String(utf16CodeUnits: textPtr, count: len) : ""
  let weight: UIFont.Weight = bold != 0 ? .semibold : .regular
  let font = UIFont.systemFont(ofSize: size, weight: weight)
  let attrs: [NSAttributedString.Key: Any] = [.font: font]
  let constraint = CGSize(
    width: maxW > 0 && maxW < 100000 ? maxW : .greatestFiniteMagnitude,
    height: .greatestFiniteMagnitude
  )
  let measuree = string.isEmpty ? " " : string
  let rect = (measuree as NSString).boundingRect(
    with: constraint,
    options: [.usesLineFragmentOrigin, .usesFontLeading],
    attributes: attrs,
    context: nil
  )
  let w = string.isEmpty ? 0.0 : Double(rect.width)
  let wi = Int64((w * 64).rounded(.up)) & 0xffffffff
  let hi = Int64((Double(rect.height) * 64).rounded(.up)) & 0xffffffff
  return (wi << 32) | hi
}
