import Foundation
import UserNotifications

/// What cancels the reminders a gesture made pointless (the extension: the
/// system's notification centre, which the App Group shares with the app).
protocol NotificationCancelling {
  func cancel(ids: [String])
}

struct SystemNotifications: NotificationCancelling {
  /// flutter_local_notifications names a request by its id, as a string.
  func cancel(ids: [String]) {
    UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
  }
}

/// The gestures made on widget 5 (chantier 12, lot 2, spec « Le chemin du
/// geste »): one App Group entry per gesture, `dd_widget_gesture.<id>`,
/// laid over the app's summary at every load until the app takes them into
/// its copy and removes them. The extension never writes the summary.
enum Gestures {
  static let prefix = "dd_widget_gesture."
  static let remindersKey = "dd_widget_reminders"
  static let cancelledPrefix = "dd_widget_cancelled."

  /// One tap decided at a time: two the system runs at once would both read
  /// the queue before either wrote (final review).
  private static let lock = NSLock()

  struct Entry: Codable {
    let id: String
    let account: String
    let tracker: String
    let day: String
    /// The colour set; nil: the day cleared.
    let c: String?
    let l: String?
    /// What the widget showed for that day just before the tap.
    let before: String?
    let noted: Bool
    let t: Int64

    private enum CodingKeys: String, CodingKey { case id, account, tracker, day, c, l, before, noted, t }

    init(id: String, account: String, tracker: String, day: String, c: String?, l: String?, before: String?, noted: Bool, t: Int64) {
      (self.id, self.account, self.tracker, self.day, self.c, self.l, self.before, self.noted, self.t) =
        (id, account, tracker, day, c, l, before, noted, t)
    }

    // The nulls written as nulls: the app reads `before` and `c` as keys.
    func encode(to encoder: Encoder) throws {
      var e = encoder.container(keyedBy: CodingKeys.self)
      try e.encode(id, forKey: .id)
      try e.encode(account, forKey: .account)
      try e.encode(tracker, forKey: .tracker)
      try e.encode(day, forKey: .day)
      try e.encode(c, forKey: .c)
      try e.encode(l, forKey: .l)
      try e.encode(before, forKey: .before)
      try e.encode(noted, forKey: .noted)
      try e.encode(t, forKey: .t)
    }
  }

  /// The queue, oldest first; unreadable entries left out (the app removes them).
  static func entries(_ defaults: UserDefaults?) -> [Entry] {
    (defaults?.dictionaryRepresentation() ?? [:])
      .filter { $0.key.hasPrefix(prefix) }
      .compactMap { ($0.value as? String).flatMap { try? JSONDecoder().decode(Entry.self, from: Data($0.utf8)) } }
      .sorted { ($0.t, $0.id) < ($1.t, $1.id) }
  }

  /// A tap on a colour of [legend] for [tracker], on [day] — the day the
  /// widget showed (`YYYY-MM-DD`). Decided now, from the summary and the
  /// queue, never from what the button showed when drawn: the colour of the
  /// day clears it, except a day with a comment (nothing then: the button
  /// is a link to the app); another colour replaces it. A shown day older
  /// than yesterday, or after today, colours nothing. True when a gesture
  /// was written; then, if it set a colour, the reminders it made pointless
  /// are cancelled.
  @discardableResult
  static func tap(defaults: UserDefaults, tracker: String, legend: String, day: String, now: Date,
                  timeZone: TimeZone = .current, notifications: NotificationCancelling) -> Bool {
    lock.lock()
    defer { lock.unlock() }
    guard let summary = WidgetSummary.load(defaults: defaults), let account = summary.account,
          let t = summary.trackers.first(where: { $0.id == tracker }),
          let colour = t.legend.first(where: { $0.id == legend }),
          let shown = WidgetSummary.parse(day), let i = t.index(of: shown),
          let back = WidgetSummary.daysBetween(shown, WidgetSummary.today(now: now, timeZone: timeZone)), back == 0 || back == 1
    else { return false }
    let before = t.color(on: shown).map { t.colors[$0].c }
    let noted = t.noted.contains(i)
    let clears = before?.uppercased() == colour.c.uppercased()
    if clears && noted { return false }
    // After every entry already queued, even with the clock moved back: the
    // queue's order is the order the taps were decided in.
    let at = Int64((now.timeIntervalSince1970 * 1000).rounded())
    let stamp = max(at, (entries(defaults).map(\.t).max() ?? at - 1) + 1)
    let entry = Entry(id: UUID().uuidString.lowercased(), account: account, tracker: tracker, day: day,
                      c: clears ? nil : colour.c, l: clears ? nil : colour.id, before: before, noted: noted, t: stamp)
    guard let data = try? JSONEncoder().encode(entry), let json = String(data: data, encoding: .utf8) else { return false }
    defaults.set(json, forKey: prefix + entry.id)
    if !clears { cancelReminders(defaults: defaults, account: account, day: day, now: now, notifications: notifications) }
    return true
  }

  private struct Plan: Decodable {
    struct Item: Decodable {
      let id: Int
      let at: String
      let day: String
      let trackers: [String]
    }
    /// An item that cannot be read is left out, the others kept — as on
    /// Android (final review, M6).
    struct Readable: Decodable {
      let item: Item?
      init(from decoder: Decoder) throws { item = try? Item(from: decoder) }
    }
    let account: String
    let items: [Readable]
  }

  /// The plan's reminders of [day] whose trackers are all coloured now, and
  /// the last message: cancelled once each, noted for the app.
  private static func cancelReminders(defaults: UserDefaults, account: String, day: String, now: Date, notifications: NotificationCancelling) {
    guard let text = defaults.string(forKey: remindersKey), let plan = try? JSONDecoder().decode(Plan.self, from: Data(text.utf8)),
          plan.account == account, let summary = WidgetSummary.load(defaults: defaults), let shown = WidgetSummary.parse(day)
    else { return }
    let iso = ISO8601DateFormatter()
    iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let plain = ISO8601DateFormatter()
    for item in plan.items.compactMap(\.item) {
      guard let at = iso.date(from: item.at) ?? plain.date(from: item.at), at > now else { continue }
      let note = "\(cancelledPrefix)\(item.id)@\(item.at)"
      if defaults.string(forKey: note) != nil { continue }
      let pointless = item.id == 9 || (item.day == day && !item.trackers.isEmpty && item.trackers.allSatisfy { id in
        summary.trackers.first(where: { $0.id == id })?.color(on: shown) != nil
      })
      guard pointless else { continue }
      notifications.cancel(ids: [String(item.id)])
      defaults.set(item.at, forKey: note)
    }
  }
}
