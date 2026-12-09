import SwiftUI

/// A day's dot (the mock-ups' styles): its colour; an empty day; a coming
/// day, pale; « À colorier », a dashed accent circle; or nothing.
enum DotStyle {
  case filled(Color)
  case empty
  case coming
  case toColour
  case hidden
}

struct DayDot: View {
  let style: DotStyle
  let size: CGFloat
  let ringed: Bool
  let theme: WidgetTheme

  init(_ style: DotStyle, size: CGFloat, ringed: Bool = false, theme: WidgetTheme) {
    self.style = style
    self.size = size
    self.ringed = ringed
    self.theme = theme
  }

  var body: some View {
    shape
      .frame(width: size, height: size)
      .overlay {
        // Today's ring: a gap of the shell, then the accent.
        if ringed {
          let gap: CGFloat = size >= 40 ? 3 : 2
          let line: CGFloat = size >= 40 ? 2 : 1.5
          ZStack {
            Circle().stroke(theme.shell, lineWidth: gap).padding(-gap / 2)
            Circle().stroke(theme.accent, lineWidth: line).padding(-(gap + line / 2))
          }
        }
      }
  }

  @ViewBuilder private var shape: some View {
    switch style {
    case .filled(let c):
      Circle().fill(c)
    case .empty:
      Circle().fill(theme.dotEmpty).overlay(Circle().strokeBorder(theme.dotBorder, lineWidth: 1))
    case .coming:
      Circle().fill(theme.dotEmpty).opacity(0.55)
    case .toColour:
      let line: CGFloat = size >= 40 ? 2 : 1.5
      let dash: [CGFloat] = size >= 40 ? [5, 4] : size >= 12 ? [2.4, 1.8] : [1.4, 1.2]
      Circle().strokeBorder(theme.accent, style: StrokeStyle(lineWidth: line, dash: dash))
    case .hidden:
      Color.clear
    }
  }
}

extension WidgetSummary {
  /// The style of [day] in [tracker], [today] being today: coming after it,
  /// its colour, « À colorier » for today empty on a « tous les jours »
  /// tracker, otherwise empty.
  func style(_ tracker: Tracker, _ day: DateComponents, today: DateComponents) -> DotStyle {
    if let n = Self.daysBetween(today, day), n > 0 { return .coming }
    if let c = tracker.color(on: day) { return .filled(Color(hex: tracker.colors[c].c)) }
    if Self.same(day, today) && tracker.daily { return .toColour }
    return .empty
  }

  static func same(_ a: DateComponents, _ b: DateComponents) -> Bool {
    a.year == b.year && a.month == b.month && a.day == b.day
  }

  /// Today ringed, unless « À colorier » marks it.
  func ringed(_ tracker: Tracker, _ day: DateComponents, today: DateComponents) -> Bool {
    guard Self.same(day, today) else { return false }
    if case .toColour = style(tracker, day, today: today) { return false }
    return true
  }
}
