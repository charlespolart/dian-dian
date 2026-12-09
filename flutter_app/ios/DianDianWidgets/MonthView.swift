import SwiftUI

/// Widget 3, « Le mois » (small): a tracker's month, Monday first.
struct MonthView: View {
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
    let grid = WidgetSummary.monthGrid(of: today)
    let weeks = grid.count / 7
    let todayColumn = s.weekdayIndex(of: today)
    let letters = s.list("wl")
    let months = s.list("m")
    let month = months.indices.contains((today.month ?? 1) - 1) ? months[(today.month ?? 1) - 1] : ""
    return VStack(spacing: 5) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(t.name.uppercased()).font(WidgetFont.name(10)).lineLimit(1).privacySensitive()
        Spacer(minLength: 0)
        Text(month.uppercased()).font(WidgetFont.pixel(10)).lineLimit(1).layoutPriority(1)
      }
      HStack(spacing: 0) {
        ForEach(0..<7, id: \.self) { i in
          Text(letters.indices.contains(i) ? letters[i] : "").font(WidgetFont.text(9))
            .foregroundStyle(i == todayColumn ? theme.accent : theme.text)
            .frame(maxWidth: .infinity)
        }
      }
      VStack(spacing: weeks > 5 ? 3 : 5) {
        ForEach(0..<weeks, id: \.self) { w in
          HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { d in
              Group {
                if let day = grid[w * 7 + d] {
                  DayDot(s.style(t, day, today: today), size: 14, ringed: s.ringed(t, day, today: today), theme: theme)
                } else {
                  DayDot(.hidden, size: 14, theme: theme)
                }
              }
              .frame(maxWidth: .infinity)
            }
          }
        }
      }
      .privacySensitive()
      Spacer(minLength: 0)
    }
    .padding(.vertical, 13)
    .padding(.horizontal, 12)
    .foregroundStyle(theme.text)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(s.monthLabel(t, today: today))
    .widgetURL(WidgetLinkURL.make("month", kind: "month", tracker: t.id))
  }
}
