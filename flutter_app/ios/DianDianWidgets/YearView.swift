import SwiftUI

/// Widget 4, « L'année » (large): a tracker's whole year, the app's 12 × 31.
struct YearView: View {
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

  private static func length(_ year: Int, _ month: Int) -> Int {
    WidgetSummary.monthGrid(of: DateComponents(year: year, month: month, day: 1)).compactMap { $0 }.count
  }

  private func content(_ s: WidgetSummary, _ t: WidgetSummary.Tracker, _ theme: WidgetTheme) -> some View {
    let year = today.year ?? 2026
    let letters = s.list("ml")
    return VStack(spacing: 6) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(t.name.uppercased()).font(WidgetFont.name(11)).lineLimit(1).privacySensitive()
        Spacer(minLength: 0)
        Text(String(year)).font(WidgetFont.pixel(11)).layoutPriority(1)
      }
      HStack(spacing: 0) {
        ForEach(0..<12, id: \.self) { m in
          Text(letters.indices.contains(m) ? letters[m] : "").font(WidgetFont.text(10))
            .foregroundStyle(m + 1 == today.month ? theme.accent : theme.text)
            .frame(maxWidth: .infinity)
        }
      }
      HStack(alignment: .top, spacing: 0) {
        ForEach(1...12, id: \.self) { m in
          let days = Self.length(year, m)
          VStack(spacing: 3) {
            ForEach(1...31, id: \.self) { d in
              if d <= days {
                let day = DateComponents(year: year, month: m, day: d)
                DayDot(s.style(t, day, today: today), size: 7, ringed: s.ringed(t, day, today: today), theme: theme)
              } else {
                DayDot(.hidden, size: 7, theme: theme)
              }
            }
          }
          .frame(maxWidth: .infinity)
        }
      }
      .privacySensitive()
      Spacer(minLength: 0)
    }
    .padding(.vertical, 14)
    .padding(.horizontal, 16)
    .foregroundStyle(theme.text)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(s.yearLabel(t, today: today))
    .widgetURL(WidgetLinkURL.make("year", kind: "year", tracker: t.id))
  }
}
