import SwiftUI
import WidgetKit

/// Widget 6 on the Lock Screen: how many « tous les jours » trackers are
/// coloured today. No name, no colour: the system's.
struct LockCircleView: View {
  let summary: WidgetSummary?
  let today: DateComponents

  private var count: (done: Int, total: Int) { summary?.lock(on: today) ?? (0, 0) }

  private var value: String {
    let c = count
    return summary == nil || c.total == 0 ? "–" : "\(c.done)/\(c.total)"
  }

  var body: some View {
    let done = Double(count.done)
    let total = Double(max(count.total, 1))
    Gauge(value: done, in: 0...total) {
      Text("")
    } currentValueLabel: {
      Text(value).font(WidgetFont.pixel(13))
    }
    .gaugeStyle(.accessoryCircularCapacity)
    .widgetAccentable()
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(summary?.lockLabel(today: today) ?? PlaceholderView.openText)
    .widgetURL(WidgetLinkURL.make("list", kind: "lock"))
  }
}

struct LockBandView: View {
  let summary: WidgetSummary?
  let today: DateComponents

  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(summary?.words("brand") ?? "DIAN DIAN").font(WidgetFont.name(10)).opacity(0.85)
      Text(summary?.lockLine(today: today) ?? PlaceholderView.openText)
        .font(WidgetFont.text(13)).lineLimit(1).minimumScaleFactor(0.7)
      if let summary {
        let daily = summary.trackers.filter { $0.daily && !$0.cycle }
        HStack(spacing: 5) {
          ForEach(daily.prefix(10)) { t in
            if t.color(on: today) != nil {
              Circle().frame(width: 9, height: 9)
            } else {
              Circle().strokeBorder(lineWidth: 1.5).frame(width: 9, height: 9)
            }
          }
        }
        .padding(.top, 2)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .widgetAccentable()
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(summary?.lockLabel(today: today) ?? PlaceholderView.openText)
    .widgetURL(WidgetLinkURL.make("list", kind: "lock"))
  }
}
