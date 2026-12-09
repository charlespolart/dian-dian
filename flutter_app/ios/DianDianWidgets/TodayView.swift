import SwiftUI

/// Widget 1, « Aujourd'hui » (small): a tracker's day in big, its week below.
struct TodayView: View {
  let summary: WidgetSummary?
  let trackerId: String?
  let today: DateComponents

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
    let style = s.style(t, today, today: today)
    let label: String = {
      if let c = t.color(on: today) { return t.colors[c].l }
      if case .toColour = style { return s.words("toColour") }
      return ""
    }()
    return VStack(spacing: 0) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(t.name.uppercased()).font(WidgetFont.name(11)).lineLimit(1).privacySensitive()
        Spacer(minLength: 0)
        Text(s.format(s.words("dShort"), day: today)).font(WidgetFont.text(11)).lineLimit(1).layoutPriority(1)
      }
      Spacer(minLength: 0)
      VStack(spacing: 6) {
        DayDot(style, size: 56, ringed: s.ringed(t, today, today: today), theme: theme)
          .overlay {
            if case .toColour = style { Text("+").font(WidgetFont.pixel(22)).foregroundStyle(theme.accent) }
          }
          .privacySensitive()
        Text(label.isEmpty ? " " : label).font(WidgetFont.text(13)).lineLimit(1).privacySensitive()
      }
      Spacer(minLength: 0)
      HStack(spacing: 0) {
        ForEach(Array(WidgetSummary.week(of: today).enumerated()), id: \.offset) { i, day in
          if i > 0 { Spacer(minLength: 0) }
          DayDot(s.style(t, day, today: today), size: 12, ringed: s.ringed(t, day, today: today), theme: theme)
        }
      }
      .privacySensitive()
    }
    .padding(14)
    .foregroundStyle(theme.text)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(s.dayLabel(t, today))
    .widgetURL(WidgetLinkURL.make("today", kind: "today", tracker: t.id))
  }
}
