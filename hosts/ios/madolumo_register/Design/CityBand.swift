import SwiftUI
import UIKit

/// 登录入口那一屏的夜景底：一张静帧 + 底部淡出。
struct CityBand: View {
  let height: CGFloat

  private static let fadeHeight: CGFloat = 48

  private static let bandImage: UIImage? = {
    if let path = Bundle.main.path(forResource: "CityBand", ofType: "jpg"),
       let img = UIImage(contentsOfFile: path) {
      return img
    }
    return UIImage(named: "CityBand")
  }()

  var body: some View {
    GeometryReader { geo in
      ZStack(alignment: .bottom) {
        if let uiImage = Self.bandImage {
          Image(uiImage: uiImage)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            .clipped()
        } else {
          Tokens.Night.panel
        }

        LinearGradient(
          colors: [Tokens.Night.panel.opacity(0), Tokens.Night.panel],
          startPoint: .top,
          endPoint: .bottom
        )
        .frame(height: Self.fadeHeight)
      }
    }
    .frame(height: height)
    .environment(\.colorScheme, .dark)
  }
}
