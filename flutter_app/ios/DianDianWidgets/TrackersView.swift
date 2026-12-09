import SwiftUI

/// Widget 2, « Mes trackers » (medium): up to four trackers and their week.
struct TrackersView: View {
  let summary: WidgetSummary?
  let today: DateComponents

  var body: some View {
    if let summary, !summary.listed.isEmpty {
      content(summary, WidgetTheme(summary))
    } else if let summary {
      PlaceholderView(text: summary.words("noTracker"), theme: WidgetTheme(summary))
        .widgetURL(WidgetLinkURL.make("list", kind: "trackers"))
    } else {
      PlaceholderView(text: PlaceholderView.openText, theme: .fallback)
        .widgetURL(WidgetLinkURL.make("list", kind: "trackers"))
    }
  }

  private func content(_ s: WidgetSummary, _ theme: WidgetTheme) -> some View {
    let week = WidgetSummary.week(of: today)
    let todayColumn = s.weekdayIndex(of: today)
    let letters = s.list("wl")
    return VStack(alignment: .leading, spacing: 8) {
      Link(destination: WidgetLinkURL.make("list", kind: "trackers")) {
        HStack(spacing: 10) {
          Text(s.format(s.words("dMedium"), day: today)).font(WidgetFont.text(11)).lineLimit(1)
            .frame(width: 104, alignment: .leading)
          ForEach(0..<7, id: \.self) { i in
            Text(letters.indices.contains(i) ? letters[i] : "").font(WidgetFont.text(11))
              .foregroundStyle(i == todayColumn ? theme.accent : theme.text)
              .frame(width: 22)
          }
        }
        // Read as the date, as on Android — not the date then seven letters (final review, m5).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(s.format(s.words("dLong"), day: today))
      }
      ForEach(s.listed) { t in
        Link(destination: WidgetLinkURL.make("today", kind: "trackers", tracker: t.id)) {
          HStack(spacing: 10) {
            Text(t.name).font(WidgetFont.text(13)).lineLimit(1).frame(width: 104, alignment: .leading)
            ForEach(Array(week.enumerated()), id: \.offset) { _, day in
              DayDot(s.style(t, day, today: today), size: 14, ringed: s.ringed(t, day, today: today), theme: theme)
                .frame(width: 22)
            }
          }
          .frame(height: 22)
          .privacySensitive()
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(s.dayLabel(t, today))
        }
      }
      Spacer(minLength: 0)
    }
    .padding(.vertical, 14)
    .padding(.horizontal, 16)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .foregroundStyle(theme.text)
  }
}
