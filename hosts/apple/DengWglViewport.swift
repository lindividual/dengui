#if canImport(SwiftUI)
import SwiftUI

/// Native SwiftUI 3D-projected viewport for DengUI V3 `custom_slot("wgl_viewport")`.
/// Driven live by the `wgl_scene` slice: `{ speed: 0..100, wireframe: Bool, shader: "PBR" | "Normals" | "Depth" }`.
public struct DengWglViewportView: View {
  private let speed: Double
  private let wireframe: Bool
  private let shader: String

  private struct Vec3 {
    let x: Double
    let y: Double
    let z: Double
  }

  private struct FaceDef {
    let indices: [Int]
    let normal: Vec3
  }

  private static let cubeVerts: [Vec3] = [
    Vec3(x: -1, y: -1, z: -1), Vec3(x:  1, y: -1, z: -1),
    Vec3(x:  1, y:  1, z: -1), Vec3(x: -1, y:  1, z: -1),
    Vec3(x: -1, y: -1, z:  1), Vec3(x:  1, y: -1, z:  1),
    Vec3(x:  1, y:  1, z:  1), Vec3(x: -1, y:  1, z:  1),
  ]

  private static let cubeFaces: [FaceDef] = [
    FaceDef(indices: [0, 3, 2, 1], normal: Vec3(x:  0, y:  0, z: -1)),
    FaceDef(indices: [4, 5, 6, 7], normal: Vec3(x:  0, y:  0, z:  1)),
    FaceDef(indices: [0, 1, 5, 4], normal: Vec3(x:  0, y: -1, z:  0)),
    FaceDef(indices: [3, 7, 6, 2], normal: Vec3(x:  0, y:  1, z:  0)),
    FaceDef(indices: [0, 4, 7, 3], normal: Vec3(x: -1, y:  0, z:  0)),
    FaceDef(indices: [1, 2, 6, 5], normal: Vec3(x:  1, y:  0, z:  0)),
  ]

  public init(slice: [String: Any]? = nil) {
    let rawSpeed = (slice?["speed"] as? NSNumber)?.doubleValue ?? 45.0
    self.speed = min(max(rawSpeed, 0.0), 100.0)
    self.wireframe = (slice?["wireframe"] as? Bool) ?? false
    let rawShader = (slice?["shader"] as? String) ?? "PBR"
    self.shader = (rawShader == "Normals" || rawShader == "Depth") ? rawShader : "PBR"
  }

  public init(store: DengPrimitiveTreeStore, sliceKey: String = "wgl_scene") {
    self.init(slice: store.sliceDictionary(sliceKey))
  }

  public var body: some View {
    ZStack(alignment: .bottomLeading) {
      TimelineView(.animation) { context in
        Canvas { gc, size in
          let w = size.width
          let h = size.height
          gc.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.059, green: 0.09, blue: 0.165)))

          let t = context.date.timeIntervalSinceReferenceDate
          let omega = (speed / 100.0) * 2.2
          let ry = 0.72 + t * omega
          let rx = 0.45 + t * omega * 0.62

          let transformed = Self.cubeVerts.map { rotate($0, rx: rx, ry: ry) }
          let scale = min(w, h) * 0.62
          let dist = 4.2
          let projected: [CGPoint] = transformed.map { p in
            let f = scale / max(0.5, dist - p.z)
            return CGPoint(x: w * 0.5 + p.x * f, y: h * 0.5 - p.y * f)
          }

          let sortedFaces = Self.cubeFaces.map { face -> (FaceDef, Vec3, Double) in
            let rn = rotate(face.normal, rx: rx, ry: ry)
            let avgZ = face.indices.reduce(0.0) { $0 + transformed[$1].z } / Double(face.indices.count)
            return (face, rn, avgZ)
          }.sorted { $0.2 < $1.2 }

          for (face, rn, avgZ) in sortedFaces {
            if !wireframe && rn.z <= 0 { continue }
            var path = Path()
            let pts = face.indices.map { projected[$0] }
            path.move(to: pts[0])
            for pt in pts.dropFirst() { path.addLine(to: pt) }
            path.closeSubpath()

            if wireframe {
              gc.stroke(path, with: .color(Color(red: 0.22, green: 0.74, blue: 0.97)), lineWidth: max(1.2, w * 0.003))
            } else {
              let fill = shadeColor(normal: rn, avgZ: avgZ)
              gc.fill(path, with: .color(fill))
              gc.stroke(path, with: .color(Color.white.opacity(0.16)), lineWidth: 1.0)
            }
          }
        }
      }

      Text("SwiftUI 3D · \(shader)\(wireframe ? " · Wireframe" : "") · \(Int(speed))%")
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(Color(red: 0.89, green: 0.91, blue: 0.94))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color(red: 0.059, green: 0.09, blue: 0.165).opacity(0.72), in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.22), lineWidth: 1))
        .padding(10)
        .allowsHitTesting(false)
    }
    .clipShape(RoundedRectangle(cornerRadius: 12))
  }

  private func rotate(_ p: Vec3, rx: Double, ry: Double) -> Vec3 {
    let cy = cos(ry), sy = sin(ry)
    let x1 = p.x * cy + p.z * sy
    let z1 = -p.x * sy + p.z * cy
    let cx = cos(rx), sx = sin(rx)
    let y2 = p.y * cx - z1 * sx
    let z2 = p.y * sx + z1 * cx
    return Vec3(x: x1, y: y2, z: z2)
  }

  private func clamp01(_ v: Double) -> Double {
    min(max(v, 0.0), 1.0)
  }

  private func shadeColor(normal rn: Vec3, avgZ: Double) -> Color {
    switch shader {
    case "Normals":
      return Color(
        red: clamp01(rn.x * 0.5 + 0.5),
        green: clamp01(rn.y * 0.5 + 0.5),
        blue: clamp01(rn.z * 0.5 + 0.5)
      )
    case "Depth":
      let d = clamp01((avgZ + 1.5) / 3.0)
      return Color(red: d * 0.85, green: d * 0.92, blue: d)
    default:
      let diff = max(0.0, rn.x * 0.52 + rn.y * 0.66 + rn.z * 0.54)
      let spec = pow(max(0.0, rn.z), 10.0) * 0.45
      return Color(
        red: clamp01(0.10 + diff * 0.25 + spec),
        green: clamp01(0.24 + diff * 0.48 + spec),
        blue: clamp01(0.50 + diff * 0.48 + spec)
      )
    }
  }
}
#endif
