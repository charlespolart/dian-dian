import SwiftUI
import WidgetKit

extension Color {
  /// `#RRGGBB` from the summary.
  init(hex: String, fallback: Color = .gray) {
    if let c = WidgetSummary.rgb(hex) {
      self = Color(red: Double(c.r) / 255, green: Double(c.g) / 255, blue: Double(c.b) / 255)
    } else {
      self = fallback
    }
  }
}

/// The app's theme, as the summary carries it (spec « Thème, langue, polices »).
struct WidgetTheme {
  let shell, border, text, accent, dotEmpty, dotBorder: Color

  init(shell: Color, border: Color, text: Color, accent: Color, dotEmpty: Color, dotBorder: Color) {
    self.shell = shell
    self.border = border
    self.text = text
    self.accent = accent
    self.dotEmpty = dotEmpty
    self.dotBorder = dotBorder
  }

  init(_ summary: WidgetSummary) {
    let t = summary.theme
    self.init(shell: Color(hex: t.shell), border: Color(hex: t.border), text: Color(hex: t.text),
              accent: Color(hex: t.accent), dotEmpty: Color(hex: t.dotEmpty), dotBorder: Color(hex: t.dotBorder))
  }

  /// No summary (no session): the app's default theme.
  static let fallback = WidgetTheme(shell: Color(hex: "#FAF5EA"), border: Color(hex: "#D8CDB5"), text: Color(hex: "#6A6880"),
                                    accent: Color(hex: "#8080A8"), dotEmpty: Color(hex: "#EFE8D0"), dotBorder: Color(hex: "#D0C8B0"))
}

/// The app's fonts, at fixed sizes: the widgets keep the mock-ups' layout.
enum WidgetFont {
  static func name(_ size: CGFloat) -> Font { .custom("Silkscreen-Bold", fixedSize: size) }
  static func pixel(_ size: CGFloat) -> Font { .custom("Silkscreen-Regular", fixedSize: size) }
  static func text(_ size: CGFloat) -> Font { .custom("DotGothic16-Regular", fixedSize: size) }
}

/// The widgets' links: `mydiandian://widget/<target>?w=<kind>[&t=<id>]`.
enum WidgetLinkURL {
  static func make(_ target: String, kind: String, tracker: String? = nil) -> URL {
    var c = URLComponents()
    c.scheme = "mydiandian"
    c.host = "widget"
    c.path = "/" + target
    c.queryItems = [URLQueryItem(name: "w", value: kind)] + (tracker.map { [URLQueryItem(name: "t", value: $0)] } ?? [])
    return c.url!
  }
}

extension View {
  /// The theme's shell and its 1-pt border, as the widget's background.
  func widgetShell(_ theme: WidgetTheme) -> some View {
    containerBackground(for: .widget) {
      ZStack {
        theme.shell
        ContainerRelativeShape().strokeBorder(theme.border, lineWidth: 1)
      }
    }
  }
}
