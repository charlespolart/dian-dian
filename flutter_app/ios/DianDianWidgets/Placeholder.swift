import SwiftUI

/// No session (« Ouvrez Dian Dian »), or no tracker (« Créez un tracker »).
struct PlaceholderView: View {
  static var openText: String { String(localized: "Open Dian Dian") }

  let text: String
  let theme: WidgetTheme

  var body: some View {
    VStack(spacing: 8) {
      Text("DIAN DIAN").font(WidgetFont.name(11))
      Text(text).font(WidgetFont.text(13)).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.8)
    }
    .foregroundStyle(theme.text)
    .padding(14)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
