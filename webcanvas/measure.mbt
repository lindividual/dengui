///|
/// Text measurement for the web canvas shell, implemented host-side
/// with the canvas 2D API. The host installs `dengui_measure` before
/// the bundle loads; it returns fixed-point integers as "w64,h64"
/// (value × 64), mirroring the native shells' packing contract.
extern "js" fn measure_packed(
  text : String,
  size : Double,
  bold : Int32,
  max_w : Double,
) -> String = "dengui_measure"

///|
fn parse_packed(packed : String) -> (Double, Double) {
  let comma = {
    let mut found = 0
    for i in 0..<packed.length() {
      if packed[i] == ',' {
        found = i
        break
      }
    }
    found
  }
  let w64 = @string.parse_int(packed[0:comma].to_owned()) catch { _ => 0 }
  let h64 = @string.parse_int(packed[comma + 1:].to_owned()) catch { _ => 0 }
  (w64.to_double() / 64.0, h64.to_double() / 64.0)
}

///|
/// The measure implementation injected into layout: same signature as
/// the native shells' CoreText measure, so layout code never knows
/// which platform it runs on.
pub fn measure(
  text : String,
  size : Double,
  bold : Bool,
  max_w : Double,
) -> (Double, Double) {
  let b = if bold { 1 } else { 0 }
  parse_packed(measure_packed(text, size, b, max_w))
}
