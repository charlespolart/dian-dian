import SwiftUI

/// Widget 5, « Colorier sans ouvrir » (medium, chantier 12 lot 2): a
/// tracker's day on the left, its legend's colours on the right as buttons
/// that colour the day without opening the app. Up to five colours; more:
/// the first four and « … », which opens the day in the app.
struct ColorView: View {
  let summary: WidgetSummary?
  let trackerId: String?
  let today: DateComponents
  /// A colour's button, from its legend id and what it shows: in the widget
  /// the extension's intent; in the tests, what it shows.
  var button: (_ legend: String, _ label: AnyView) -> AnyView = { _, label in label }

  static let maxButtons = 5
  /// The dots' row: the day's dot and the buttons' share a line, their
  /// labels another.
  static let dotHeight: CGFloat = 44
  static let labelGap: CGFloat = 6
  static let rowHeight: CGFloat = 66

  var body: some View {
    if let summary, let tracker = summary.tracker(id: trackerId) {
      content(summary, tracker, WidgetTheme(summary))
    } else if let summary {
      PlaceholderView(text: summary.words("noTracker"), theme: WidgetTheme(summary))
    } else {
      PlaceholderView(text: PlaceholderView.openText, theme: .fallback)
    }
  }

  private func content(_ s: WidgetSummary, _ t: WidgetSummary.Tracker, _ theme: WidgetTheme) -> some View {
    VStack(spacing: 0) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(t.name.uppercased()).font(WidgetFont.name(11)).lineLimit(1).privacySensitive()
        Spacer(minLength: 0)
        Text(s.format(s.words("dMedium"), day: today)).font(WidgetFont.text(11)).lineLimit(1).layoutPriority(1)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(s.dayLabel(t, today))
      Spacer(minLength: 0)
      if t.legend.isEmpty {
        Text(s.words("noColour")).font(WidgetFont.text(13)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
      } else {
        HStack(alignment: .top, spacing: 6) {
          day(s, t, theme).frame(width: 76).accessibilityHidden(true)
          buttons(s, t, theme)
        }
        .frame(height: Self.rowHeight)
      }
      Spacer(minLength: 0)
    }
    .padding(14)
    .foregroundStyle(theme.text)
    .widgetURL(WidgetLinkURL.make("today", kind: "color", tracker: t.id))
  }

  /// Today's dot in big, and its label (or « À colorier »).
  private func day(_ s: WidgetSummary, _ t: WidgetSummary.Tracker, _ theme: WidgetTheme) -> some View {
    let style = s.style(t, today, today: today)
    let label: String = {
      if let c = t.color(on: today) { return t.colors[c].l }
      if case .toColour = style { return s.words("toColour") }
      return ""
    }()
    return VStack(spacing: Self.labelGap) {
      DayDot(style, size: Self.dotHeight, theme: theme)
        .overlay {
          if case .toColour = style { Text("+").font(WidgetFont.pixel(18)).foregroundStyle(theme.accent) }
        }
        .privacySensitive()
      Text(label.isEmpty ? " " : label).font(WidgetFont.text(10)).lineLimit(1).privacySensitive()
    }
  }

  private func buttons(_ s: WidgetSummary, _ t: WidgetSummary.Tracker, _ theme: WidgetTheme) -> some View {
    let more = t.legend.count > Self.maxButtons
    let shown = Array(t.legend.enumerated().prefix(more ? Self.maxButtons - 1 : Self.maxButtons))
    let current = t.color(on: today).map { t.colors[$0].c.uppercased() }
    let noted = t.index(of: today).map(t.noted.contains) ?? false
    let dayLink = WidgetLinkURL.make("day", kind: "color", tracker: t.id)
    let count = CGFloat(shown.count + (more ? 1 : 0))
    return GeometryReader { geo in
      // Each button's frame is its touch area (40 pt at least on the
      // smallest iPhone); the ring of the day's colour fits in its margin.
      let width = min(64, geo.size.width / count)
      let dot = min(Self.dotHeight, width - 10)
      HStack(spacing: 0) {
        ForEach(shown, id: \.offset) { n, colour in
          let picked = colour.c.uppercased() == current
          let face = AnyView(
            ButtonFace(colour: colour, label: colour.l, dot: dot, width: width, ringed: picked, theme: theme)
              .accessibilityElement(children: .ignore)
              .accessibilityLabel(speech(s, colour, n: n, picked: picked))
              .accessibilityAddTraits(.isButton)
          )
          if picked && noted {
            // Clearing it would erase the day's comment: the app decides.
            Link(destination: dayLink) { face }
          } else {
            button(colour.id ?? "", face)
          }
        }
        if more {
          Link(destination: dayLink) {
            MoreFace(dot: dot, width: width, theme: theme)
              .accessibilityElement(children: .ignore)
              .accessibilityLabel(s.words("a11yMore"))
              .accessibilityAddTraits(.isButton)
          }
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
  }

  /// « Colorier : Repos » / « Séance, choisi »; a colour without a label
  /// is « Couleur 3 ».
  private func speech(_ s: WidgetSummary, _ colour: WidgetSummary.Colour, n: Int, picked: Bool) -> String {
    let label = colour.l.isEmpty ? s.words("colourN").replacingOccurrences(of: "{n}", with: String(n + 1)) : colour.l
    return s.words(picked ? "a11yPicked" : "a11yPick").replacingOccurrences(of: "{label}", with: label)
  }
}

/// A colour's button: the dot, ringed when it is the day's, its label below.
private struct ButtonFace: View {
  let colour: WidgetSummary.Colour
  let label: String
  let dot: CGFloat
  let width: CGFloat
  let ringed: Bool
  let theme: WidgetTheme

  var body: some View {
    VStack(spacing: ColorView.labelGap) {
      DayDot(.filled(Color(hex: colour.c)), size: dot, ringed: ringed, theme: theme).frame(height: ColorView.dotHeight)
      Text(label.isEmpty ? " " : label).font(WidgetFont.text(10)).lineLimit(1).truncationMode(.tail).frame(width: width - 4)
    }
    .frame(width: width)
    .contentShape(Rectangle())
    .privacySensitive()
  }
}

/// « … »: every colour, in the app.
private struct MoreFace: View {
  let dot: CGFloat
  let width: CGFloat
  let theme: WidgetTheme

  var body: some View {
    VStack(spacing: ColorView.labelGap) {
      DayDot(.empty, size: dot, theme: theme)
        .overlay {
          // Three dots: the pixel fonts have no ellipsis.
          HStack(spacing: dot / 11) {
            ForEach(0..<3, id: \.self) { _ in Circle().fill(theme.accent).frame(width: dot / 9, height: dot / 9) }
          }
        }
        .frame(height: ColorView.dotHeight)
      Text(" ").font(WidgetFont.text(10))
    }
    .frame(width: width)
    .contentShape(Rectangle())
  }
}
