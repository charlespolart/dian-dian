import AppIntents
import WidgetKit

/// A tap on one of widget 5's colours (chantier 12, lot 2): run in the
/// extension, the app stays closed. The gesture is written in the App
/// Group's queue, the reminders it made pointless are cancelled, and every
/// widget draws again at once. On a locked iPhone (Today View) the phone
/// asks to unlock first: the day is never coloured from the lock screen.
struct ColorIntent: AppIntent {
  static let title: LocalizedStringResource = "Color the day"
  static let isDiscoverable = false
  static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

  @Parameter(title: "Tracker")
  var tracker: String

  @Parameter(title: "Color")
  var legend: String

  @Parameter(title: "Day")
  var day: String

  init() {}

  init(tracker: String, legend: String, day: String) {
    self.tracker = tracker
    self.legend = legend
    self.day = day
  }

  func perform() async throws -> some IntentResult {
    if let defaults = UserDefaults(suiteName: WidgetSummary.appGroup) {
      Gestures.tap(defaults: defaults, tracker: tracker, legend: legend, day: day, now: Date(), notifications: SystemNotifications())
    }
    WidgetCenter.shared.reloadAllTimelines()
    return .result()
  }
}
