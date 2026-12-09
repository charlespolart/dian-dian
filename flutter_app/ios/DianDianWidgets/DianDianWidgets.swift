import SwiftUI
import WidgetKit

// The widgets' bundle (chantier 12). Task 4: one widget, so the target builds.
@main
struct DianDianWidgetsBundle: WidgetBundle {
  var body: some Widget {
    TodayWidget()
  }
}

struct TodayEntry: TimelineEntry {
  let date: Date
}

struct TodayProvider: TimelineProvider {
  func placeholder(in context: Context) -> TodayEntry { TodayEntry(date: Date()) }
  func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) { completion(TodayEntry(date: Date())) }
  func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
    completion(Timeline(entries: [TodayEntry(date: Date())], policy: .never))
  }
}

struct TodayWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "DianDianToday", provider: TodayProvider()) { _ in
      Text("Dian Dian").containerBackground(.background, for: .widget)
    }
    .supportedFamilies([.systemSmall])
  }
}
