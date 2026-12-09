import XCTest

// Chantier 12, lot 2: a tap on widget 5 (spec « Le geste », « Le chemin du
// geste », « Les rappels »): the gesture written in the App Group's queue,
// laid over the summary at every load, and the reminders it makes pointless
// cancelled.
final class WidgetGestureTests: XCTestCase {

  private final class Recorder: NotificationCancelling {
    var cancelled: [String] = []
    func cancel(ids: [String]) { cancelled += ids }
  }

  private let suite = "widget-gesture-test"
  private var defaults: UserDefaults!
  private let paris = TimeZone(identifier: "Europe/Paris")!
  private var recorder: Recorder!

  /// Wednesday 9 December 2026, noon in Paris.
  private var now: Date { Date(timeIntervalSince1970: 1_796_814_000) }
  private let today = DateComponents(year: 2026, month: 12, day: 9)
  private let todayIndex = 349

  override func setUp() {
    super.setUp()
    defaults = UserDefaults(suiteName: suite)
    defaults.removePersistentDomain(forName: suite)
    recorder = Recorder()
  }

  override func tearDown() {
    defaults.removePersistentDomain(forName: suite)
    super.tearDown()
  }

  private let legend: [[String: Any]] = [
    ["c": "#FFD43B", "l": "Repos", "id": "l1"], ["c": "#8CE99A", "l": "Séance", "id": "l2"], ["c": "#74C0FC", "l": "Long", "id": "l3"],
  ]

  /// A summary of account u1: p1 and p2, both « tous les jours ».
  private func write(colors: [[String: Any]] = [], days: [Int: Int] = [:], noted: [Int] = [], account: String = "u1") {
    var d = Array(repeating: -1, count: 7 + 365)
    for (i, c) in days { d[i] = c }
    func tracker(_ id: String) -> [String: Any] {
      ["id": id, "name": "Sport \(id)", "cycle": false, "daily": true, "colors": colors, "legend": legend, "from": "2025-12-25",
       "days": id == "p1" ? d : Array(repeating: -1, count: 7 + 365), "noted": id == "p1" ? noted : []]
    }
    let json: [String: Any] = [
      "v": 1, "account": account, "theme": ["shell": "#FAF5EA", "border": "#D8CDB5", "text": "#6A6880", "accent": "#8080A8", "dotEmpty": "#EFE8D0", "dotBorder": "#D0C8B0"],
      "words": ["dMedium": "{w} {d} {m}"], "trackers": [tracker("p1"), tracker("p2")],
    ]
    defaults.set(String(data: try! JSONSerialization.data(withJSONObject: json), encoding: .utf8), forKey: WidgetSummary.key)
  }

  @discardableResult
  private func tap(_ legendId: String, tracker: String = "p1", day: String = "2026-12-09", at: Date? = nil) -> Bool {
    Gestures.tap(defaults: defaults, tracker: tracker, legend: legendId, day: day, now: at ?? now, timeZone: paris, notifications: recorder)
  }

  private var entries: [[String: Any]] {
    defaults.dictionaryRepresentation()
      .filter { $0.key.hasPrefix("dd_widget_gesture.") }
      .compactMap { ($0.value as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] } }
      .sorted { ($0["t"] as! Int64, $0["id"] as! String) < ($1["t"] as! Int64, $1["id"] as! String) }
  }

  private func shown(_ day: DateComponents? = nil, tracker: String = "p1") -> WidgetSummary.Colour? {
    let t = WidgetSummary.load(defaults: defaults)!.trackers.first { $0.id == tracker }!
    return t.color(on: day ?? today).map { t.colors[$0] }
  }

  func testSetThenOverlay() throws {
    write()
    XCTAssertTrue(tap("l2"))
    let e = try XCTUnwrap(entries.first)
    XCTAssertEqual(entries.count, 1)
    XCTAssertEqual(e["account"] as? String, "u1")
    XCTAssertEqual(e["tracker"] as? String, "p1")
    XCTAssertEqual(e["day"] as? String, "2026-12-09")
    XCTAssertEqual(e["c"] as? String, "#8CE99A")
    XCTAssertEqual(e["l"] as? String, "l2")
    XCTAssertTrue(e["before"] is NSNull)
    XCTAssertEqual(e["noted"] as? Bool, false)
    XCTAssertEqual(e["t"] as? Int64, Int64(now.timeIntervalSince1970 * 1000))
    let id = try XCTUnwrap(e["id"] as? String)
    XCTAssertNotNil(defaults.string(forKey: "dd_widget_gesture.\(id)"))
    XCTAssertEqual(shown()?.c, "#8CE99A")
    XCTAssertEqual(shown()?.l, "Séance", "a colour new to the tracker comes with its legend's label")
    XCTAssertEqual(shown()?.id, "l2")
    XCTAssertNil(shown(tracker: "p2"))
  }

  func testTwoQuickTaps() {
    write()
    XCTAssertTrue(tap("l2"))
    XCTAssertTrue(tap("l2", at: now.addingTimeInterval(1)), "decided from the queue, not from the drawn button")
    XCTAssertEqual(entries.count, 2)
    XCTAssertTrue(entries[1]["c"] is NSNull)
    XCTAssertTrue(entries[1]["l"] is NSNull)
    XCTAssertEqual(entries[1]["before"] as? String, "#8CE99A")
    XCTAssertNil(shown())
  }

  func testConcurrentTapsAreDecidedOneAfterTheOther() {
    write()
    // Two taps the system runs at once (final review, declined 1): each is
    // decided from the queue the one before left.
    DispatchQueue.concurrentPerform(iterations: 40) { _ in tap("l2") }
    let e = entries
    XCTAssertEqual(e.count, 40)
    for (i, g) in e.enumerated() {
      XCTAssertEqual(g["c"] is NSNull, i % 2 == 1, "set, clear, set… in the order they were decided")
      if i > 0 { XCTAssertEqual(g["before"] as? String, e[i - 1]["c"] as? String) }
    }
    XCTAssertNil(shown())
  }

  func testTapsStayInOrderWhenTheClockGoesBack() {
    write()
    XCTAssertTrue(tap("l2"))
    XCTAssertTrue(tap("l1", at: now.addingTimeInterval(-10)))
    XCTAssertEqual(entries.map { $0["c"] as? String }, ["#8CE99A", "#FFD43B"], "the later tap stays later")
    XCTAssertEqual(entries[1]["before"] as? String, "#8CE99A")
    XCTAssertEqual(shown()?.c, "#FFD43B")
  }

  func testReplace() {
    write(colors: [["c": "#8CE99A", "l": "Séance", "id": "l2"]], days: [todayIndex: 0])
    XCTAssertTrue(tap("l1"))
    XCTAssertEqual(entries.single?["before"] as? String, "#8CE99A")
    XCTAssertEqual(shown()?.c, "#FFD43B")
    XCTAssertEqual(shown()?.l, "Repos")
    XCTAssertNil(shown(DateComponents(year: 2026, month: 12, day: 8)))
  }

  func testCommentedDayIsNotCleared() {
    write(colors: [["c": "#8CE99A", "l": "Séance", "id": "l2"]], days: [todayIndex: 0], noted: [todayIndex])
    XCTAssertFalse(tap("l2"), "clearing would erase the comment: the app decides")
    XCTAssertTrue(entries.isEmpty)
    XCTAssertTrue(tap("l1"))
    XCTAssertEqual(entries.single?["noted"] as? Bool, true)
    XCTAssertEqual(shown()?.c, "#FFD43B", "a new colour keeps the comment")
  }

  func testShownDay() {
    write()
    XCTAssertTrue(tap("l2", day: "2026-12-08"), "a widget not redrawn since midnight colours the day it shows")
    XCTAssertEqual(shown(DateComponents(year: 2026, month: 12, day: 8))?.c, "#8CE99A")
    XCTAssertNil(shown())
    XCTAssertFalse(tap("l2", day: "2026-12-07"))
    XCTAssertFalse(tap("l2", day: "2026-12-10"))
    XCTAssertFalse(tap("l2", day: "nope"))
    XCTAssertFalse(tap("l9"), "a colour not in the legend")
    XCTAssertFalse(tap("l2", tracker: "gone"))
    XCTAssertEqual(entries.count, 1)
  }

  func testOtherAccountIgnored() {
    write()
    defaults.set(##"{"id":"x","account":"B","tracker":"p1","day":"2026-12-09","c":"#8CE99A","l":"l2","before":null,"noted":false,"t":1}"##,
                 forKey: "dd_widget_gesture.x")
    defaults.set("not json", forKey: "dd_widget_gesture.y")
    XCTAssertNil(shown(), "B's gesture is not laid over u1's summary")
    write(account: "B")
    XCTAssertEqual(shown()?.c, "#8CE99A")
  }

  func testNoSessionNoGesture() {
    XCTAssertFalse(tap("l2"))
    XCTAssertTrue(entries.isEmpty)
  }

  /// The plan the app leaves: at, as Dart writes it.
  private func plan(account: String = "u1", _ items: [(Int, TimeInterval, String, [String])]) {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let json: [String: Any] = [
      "account": account,
      "items": items.map { ["id": $0.0, "at": f.string(from: now.addingTimeInterval($0.1)), "day": $0.2, "trackers": $0.3] as [String: Any] },
    ]
    defaults.set(String(data: try! JSONSerialization.data(withJSONObject: json), encoding: .utf8), forKey: Gestures.remindersKey)
  }

  private var notes: [String: String] {
    defaults.dictionaryRepresentation().filter { $0.key.hasPrefix("dd_widget_cancelled.") }.compactMapValues { $0 as? String }
  }

  func testRemindersCancelled() throws {
    write()
    plan([
      (1, 3600, "2026-12-09", ["p1"]),
      (2, 7200, "2026-12-09", ["p1", "p2"]),
      (3, 86400, "2026-12-10", ["p1"]),
      (4, -3600, "2026-12-09", ["p1"]),
      (9, 10 * 86400, "2026-12-19", []),
    ])
    let items = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(defaults.string(forKey: Gestures.remindersKey)!.utf8)) as? [String: Any])["items"] as! [[String: Any]]
    let at = Dictionary(uniqueKeysWithValues: items.map { ($0["id"] as! Int, $0["at"] as! String) })

    tap("l2")
    XCTAssertEqual(recorder.cancelled, ["1", "9"])
    XCTAssertEqual(notes, ["dd_widget_cancelled.1@\(at[1]!)": at[1]!, "dd_widget_cancelled.9@\(at[9]!)": at[9]!])
    tap("l1", tracker: "p2")
    XCTAssertEqual(recorder.cancelled, ["1", "9", "2"], "the last tracker it waited for")
    tap("l1", tracker: "p2")
    XCTAssertEqual(recorder.cancelled, ["1", "9", "2"], "a clear cancels nothing")
    XCTAssertEqual(notes.count, 3)
  }

  func testADamagedPlanItemLeavesTheOthers() {
    write()
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let at = f.string(from: now.addingTimeInterval(3600))
    defaults.set(#"{"account":"u1","items":[{"id":"x","at":"\#(at)","day":"2026-12-09","trackers":["p1"]},"#
      + #"{"id":1,"at":"\#(at)","day":"2026-12-09","trackers":["p1"]}]}"#, forKey: Gestures.remindersKey)
    tap("l2")
    XCTAssertEqual(recorder.cancelled, ["1"], "read item by item, as on Android (final review, M6)")
  }

  func testRemindersOfAnotherAccountUntouched() {
    write()
    plan(account: "B", [(1, 3600, "2026-12-09", ["p1"]), (9, 10 * 86400, "2026-12-19", [])])
    tap("l2")
    XCTAssertEqual(recorder.cancelled, [])
    XCTAssertTrue(notes.isEmpty)
  }

  func testYesterdaysGestureCancelsNoReminderOfToday() {
    write()
    plan([(1, 3600, "2026-12-09", ["p1"])])
    tap("l2", day: "2026-12-08")
    XCTAssertEqual(recorder.cancelled, [], "the reminder waits for today, not for yesterday")
  }
}

private extension Array {
  var single: Element? { count == 1 ? first : nil }
}
