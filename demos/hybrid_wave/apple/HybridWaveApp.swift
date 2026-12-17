import DenguiApple
import SwiftUI

private struct WaveSlice: Decodable, Equatable, Sendable {
  let freq: Double
  let amp: Double
  let phase: Double
  let kind: String
  let playing: Bool
  let samples: [Double]

  static let empty = WaveSlice(
    freq: 2.5,
    amp: 80,
    phase: 0,
    kind: "sine",
    playing: false,
    samples: []
  )
}

@MainActor
private struct WaveCanvasView: View {
  @ObservedObject var wave: SliceBox<WaveSlice>
  let ratio: CGFloat
  let onScrubPhase: (Double) -> Void

  var body: some View {
    let data = wave.value
    GeometryReader { proxy in
      ZStack(alignment: .topLeading) {
        Canvas { ctx, size in
          ctx.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .linearGradient(
              Gradient(colors: [Color(red: 0.04, green: 0.07, blue: 0.14), Color(red: 0.09, green: 0.15, blue: 0.33)]),
              startPoint: .zero,
              endPoint: CGPoint(x: size.width, y: size.height)
            )
          )
          if data.samples.count >= 2 {
            var path = Path()
            for (i, sample) in data.samples.enumerated() {
              let x = size.width * CGFloat(i) / CGFloat(data.samples.count - 1)
              let y = size.height * 0.5 - CGFloat(sample) * size.height * 0.38
              if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
              else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
            ctx.stroke(
              path,
              with: .linearGradient(
                Gradient(colors: [.cyan, .mint, .blue]),
                startPoint: .zero,
                endPoint: CGPoint(x: size.width, y: 0)
              ),
              lineWidth: 2.5
            )
          }
          let phaseX = size.width * CGFloat(data.phase.truncatingRemainder(dividingBy: .pi * 2) / (.pi * 2))
          var marker = Path()
          marker.move(to: CGPoint(x: phaseX, y: 0))
          marker.addLine(to: CGPoint(x: phaseX, y: size.height))
          ctx.stroke(marker, with: .color(.yellow.opacity(0.75)), lineWidth: 1.5)
        }
        Text("\(data.kind) · \(String(format: "%.1f", data.freq)) Hz · φ \(String(format: "%.2f", data.phase))")
          .font(.caption.monospaced().weight(.semibold))
          .foregroundStyle(.cyan)
          .padding(.horizontal, 8)
          .padding(.vertical, 4)
          .background(.black.opacity(0.45), in: Capsule())
          .padding(8)
      }
      .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
      .contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 0)
          .onChanged { value in
            guard proxy.size.width > 0 else { return }
            let norm = max(0, min(1, value.location.x / proxy.size.width))
            onScrubPhase(Double(norm) * .pi * 2)
          }
      )
    }
    .aspectRatio(ratio, contentMode: .fit)
  }
}

@main
@MainActor
struct HybridWaveApp: App {
  private let app = DenguiApplication()

  var body: some Scene {
    WindowGroup {
      DenguiView(app) { slot in
        guard slot.id == "oscilloscope" else { return nil }
        let slice = app.slice(slot.slice, initial: WaveSlice.empty)
        return AnyView(
          WaveCanvasView(wave: slice, ratio: slot.ratio) { phase in
            app.dispatchJSON("{\"event\":[\"SetPhase\",\(phase)]}")
          }
        )
      }
    }
  }
}
