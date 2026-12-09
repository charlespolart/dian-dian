import XCTest

// Chantier 12, task 4: the widgets' reading of the summary the app writes
// (spec « Le résumé partagé », « Choisir le tracker »).
final class WidgetSummaryTests: XCTestCase {

  private func day(_ y: Int, _ m: Int, _ d: Int) -> DateComponents { DateComponents(year: y, month: m, day: d) }

  /// A summary written on 2026-12-09: days from 2025-12-25 to 2026-12-31.
  private func summary(trackers: [[String: Any]], words: [String: Any] = [:]) -> WidgetSummary {
    var w: [String: Any] = [
      "w": ["lun.", "mar.", "mer.", "jeu.", "ven.", "sam.", "dim."],
      "W": ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"],
      "wl": ["L", "M", "M", "J", "V", "S", "D"],
      "m": ["janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."],
      "M": ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"],
      "ml": ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"],
      "dShort": "{w} {d}", "dMedium": "{w} {d} {m}", "dLong": "{W} {d} {M}",
      "toColour": "À colorier", "zeroIsOne": true,
    ]
    for (k, v) in words { w[k] = v }
    let json: [String: Any] = [
      "v": 1,
      "theme": ["shell": "#FAF5EA", "border": "#D8CDB5", "text": "#6A6880", "accent": "#8080A8", "dotEmpty": "#EFE8D0", "dotBorder": "#D0C8B0"],
      "words": w,
      "trackers": trackers,
    ]
    let data = try! JSONSerialization.data(withJSONObject: json)
    return try! JSONDecoder().decode(WidgetSummary.self, from: data)
  }

  private func tracker(_ id: String, cycle: Bool = false, daily: Bool = true, set: [Int: Int] = [:]) -> [String: Any] {
    var days = Array(repeating: -1, count: 7 + 365)
    for (i, c) in set { days[i] = c }
    return ["id": id, "name": "T \(id)", "cycle": cycle, "daily": daily,
            "colors": [["c": "#8CE99A", "l": "Bien", "id": "lg1"], ["c": "#123456", "l": "", "id": NSNull()]],
            "from": "2025-12-25", "days": days]
  }

  func testIndexAcrossDst() {
    // 2026-03-29 is index 7 + 31 + 28 + 28 = 94; 2026-10-25 is 7 + 273 + 24 = 304.
    let s = summary(trackers: [tracker("a", set: [94: 0, 304: 1])])
    let paris = TimeZone(identifier: "Europe/Paris")!
    var local = Calendar(identifier: .gregorian)
    local.timeZone = paris
    let lateOnSpringDay = local.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 23, minute: 30))!
    let earlyOnAutumnDay = local.date(from: DateComponents(year: 2026, month: 10, day: 25, hour: 0, minute: 30))!
    let spring = WidgetSummary.today(now: lateOnSpringDay, timeZone: paris)
    let autumn = WidgetSummary.today(now: earlyOnAutumnDay, timeZone: paris)
    XCTAssertEqual([spring.year, spring.month, spring.day], [2026, 3, 29])
    XCTAssertEqual([autumn.year, autumn.month, autumn.day], [2026, 10, 25])
    XCTAssertEqual(s.trackers[0].index(of: spring), 94)
    XCTAssertEqual(s.trackers[0].color(on: spring), 0)
    XCTAssertEqual(s.trackers[0].color(on: autumn), 1)
    XCTAssertNil(s.trackers[0].color(on: day(2026, 3, 30)))
  }

  func testNewYearWeek() {
    // Dec 28 to 31 of 2026: the last four indices.
    let n = 7 + 365
    let s = summary(trackers: [tracker("a", set: [n - 4: 0, n - 1: 1])])
    let week = WidgetSummary.week(of: day(2027, 1, 1))
    XCTAssertEqual(week.map { [$0.year!, $0.month!, $0.day!] }, [
      [2026, 12, 28], [2026, 12, 29], [2026, 12, 30], [2026, 12, 31], [2027, 1, 1], [2027, 1, 2], [2027, 1, 3],
    ])
    XCTAssertEqual(week.map { s.trackers[0].color(on: $0) }, [0, nil, nil, 1, nil, nil, nil])
  }

  func testFallback() {
    let s = summary(trackers: [tracker("c", cycle: true), tracker("a"), tracker("b")])
    XCTAssertEqual(s.tracker(id: nil)?.id, "a")
    XCTAssertEqual(s.tracker(id: "gone")?.id, "a")
    XCTAssertEqual(s.tracker(id: "b")?.id, "b")
    XCTAssertEqual(s.tracker(id: "c")?.id, "c", "the Cycle, when chosen")
    let cycles = summary(trackers: [tracker("c", cycle: true)])
    XCTAssertNil(cycles.tracker(id: nil))
    XCTAssertNil(summary(trackers: []).tracker(id: "a"))
  }

  func testListed() {
    let s = summary(trackers: [tracker("a"), tracker("c", cycle: true), tracker("b"), tracker("d"), tracker("e"), tracker("f")])
    XCTAssertEqual(s.listed.map(\.id), ["a", "b", "d", "e"])
  }

  func testLockCount() {
    let today = 7 + 342 // 2026-12-09
    let s = summary(trackers: [
      tracker("a", set: [today: 0]), tracker("b"), tracker("o", daily: false, set: [today: 0]), tracker("c", cycle: true, set: [today: 0]),
    ])
    let count = s.lock(on: day(2026, 12, 9))
    XCTAssertEqual(count.done, 1)
    XCTAssertEqual(count.total, 2)
  }

  func testNoSummary() {
    let defaults = UserDefaults(suiteName: "WidgetSummaryTests")!
    defaults.removeObject(forKey: WidgetSummary.key)
    XCTAssertNil(WidgetSummary.load(defaults: defaults))
    XCTAssertNil(WidgetSummary.load(defaults: nil))
    defaults.set("{not json", forKey: WidgetSummary.key)
    XCTAssertNil(WidgetSummary.load(defaults: defaults))
    defaults.set("{\"v\":2,\"theme\":{},\"words\":{},\"trackers\":[]}", forKey: WidgetSummary.key)
    XCTAssertNil(WidgetSummary.load(defaults: defaults), "a newer version is not read")
    let written = String(data: try! JSONSerialization.data(withJSONObject: [
      "v": 1, "theme": ["shell": "#FAF5EA", "border": "#D8CDB5", "text": "#6A6880", "accent": "#8080A8", "dotEmpty": "#EFE8D0", "dotBorder": "#D0C8B0"],
      "words": ["toColour": "À colorier", "zeroIsOne": true, "w": ["lun."]],
      "trackers": [tracker("a")],
    ]), encoding: .utf8)!
    defaults.set(written, forKey: WidgetSummary.key)
    let loaded = WidgetSummary.load(defaults: defaults)
    XCTAssertEqual(loaded?.trackers.map(\.id), ["a"])
    XCTAssertEqual(loaded?.words("toColour"), "À colorier")
    defaults.removeObject(forKey: WidgetSummary.key)
    XCTAssertEqual(WidgetSummary.key, "dd_widget_summary")
  }

  func testOutOfRange() {
    let s = summary(trackers: [tracker("a", set: [0: 0, 7 + 364: 0])])
    XCTAssertEqual(s.trackers[0].color(on: day(2025, 12, 25)), 0)
    XCTAssertEqual(s.trackers[0].color(on: day(2026, 12, 31)), 0)
    XCTAssertNil(s.trackers[0].color(on: day(2025, 12, 24)))
    XCTAssertNil(s.trackers[0].color(on: day(2027, 1, 1)))
    XCTAssertNil(s.trackers[0].index(of: day(2027, 1, 1)))
  }

  func testMonthGrid() {
    // December 2026 starts on a Tuesday and ends on a Thursday: 5 weeks.
    let grid = WidgetSummary.monthGrid(of: day(2026, 12, 9))
    XCTAssertEqual(grid.count, 35)
    XCTAssertNil(grid[0])
    XCTAssertEqual(grid[1]?.day, 1)
    XCTAssertEqual(grid[31]?.day, 31)
    XCTAssertNil(grid[32])
    // February 2027 starts on a Monday: four whole weeks.
    XCTAssertEqual(WidgetSummary.monthGrid(of: day(2027, 2, 1)).count, 28)
  }

  func testFormat() {
    let fr = summary(trackers: [])
    XCTAssertEqual(fr.format(fr.words("dMedium"), day: day(2026, 12, 9)), "mer. 9 déc.")
    XCTAssertEqual(fr.format(fr.words("dLong"), day: day(2026, 12, 9)), "mercredi 9 décembre")
    let zh = summary(trackers: [], words: [
      "w": ["周一", "周二", "周三", "周四", "周五", "周六", "周日"],
      "m": ["1月", "2月", "3月", "4月", "5月", "6月", "7月", "8月", "9月", "10月", "11月", "12月"],
      "dMedium": "{m}{d}日 {w}",
    ])
    XCTAssertEqual(zh.format(zh.words("dMedium"), day: day(2026, 12, 9)), "12月9日 周三")
    XCTAssertEqual(fr.words("missing"), "")
    XCTAssertEqual(fr.weekdayIndex(of: day(2026, 12, 9)), 2, "Wednesday, Monday first")
  }

  func testPlural() {
    let fr = summary(trackers: [], words: ["leftOne": "{n} tracker à colorier", "leftMany": "{n} trackers à colorier"])
    XCTAssertEqual(fr.plural("left", 0), "0 tracker à colorier")
    XCTAssertEqual(fr.plural("left", 1), "1 tracker à colorier")
    XCTAssertEqual(fr.plural("left", 2), "2 trackers à colorier")
    let en = summary(trackers: [], words: ["leftOne": "{n} tracker to color", "leftMany": "{n} trackers to color", "zeroIsOne": false])
    XCTAssertEqual(en.plural("left", 0), "0 trackers to color")
  }

  func testGoldenSummaryFromDart() throws {
    // Written by the Dart test « the golden summary the natives read »: a key
    // renamed there fails here (final review).
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let json = try String(contentsOf: root.appendingPathComponent("test/fixtures/widget_summary_golden.json"), encoding: .utf8)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: "widget-golden-test"))
    defaults.set(json, forKey: WidgetSummary.key)
    defer { defaults.removePersistentDomain(forName: "widget-golden-test") }
    let s = try XCTUnwrap(WidgetSummary.load(defaults: defaults))
    let today = day(2026, 12, 9)
    XCTAssertEqual(s.trackers.map(\.id), ["p1", "p2", "p3"])
    XCTAssertEqual(s.trackers.map(\.name), ["T p1", "T p2", "T p3"])
    XCTAssertEqual(s.trackers.map(\.cycle), [false, true, false])
    XCTAssertEqual(s.trackers.map(\.daily), [true, true, false])
    let t = s.trackers[0]
    func colour(_ d: DateComponents) -> WidgetSummary.Colour? { t.color(on: d).map { t.colors[$0] } }
    XCTAssertEqual(colour(today)?.c, "#8CE99A")
    XCTAssertEqual(colour(today)?.l, "Bien")
    XCTAssertEqual(colour(today)?.id, "l2")
    XCTAssertEqual(colour(day(2025, 12, 31))?.l, "Bof")
    XCTAssertEqual(colour(day(2026, 12, 8))?.c, "#123456")
    XCTAssertEqual(colour(day(2026, 12, 8))?.l, "")
    XCTAssertNil(colour(day(2026, 12, 10)))
    XCTAssertEqual(s.trackers[1].color(on: today).map { s.trackers[1].colors[$0].l }, "Règles")
    XCTAssertEqual(s.listed.map(\.id), ["p1", "p3"])
    XCTAssertEqual(s.tracker(id: nil)?.id, "p1")
    XCTAssertEqual(s.lock(on: today).done, 1)
    XCTAssertEqual(s.lock(on: today).total, 1)
    XCTAssertEqual(s.dayLabel(t, today), "T p1, mercredi 9 décembre\u{00A0}: Bien")
    XCTAssertEqual(s.theme.accent, "#8080A8")
    // Lot 2: widget 5's account, whole legend and noted days.
    XCTAssertEqual(s.account, "u1")
    XCTAssertEqual(t.legend.map(\.id), ["l1", "l2", "l4"])
    XCTAssertEqual(t.legend.map(\.c), ["#FFEC99", "#8CE99A", "#74C0FC"])
    XCTAssertEqual(t.legend.map(\.l), ["Bof", "Bien", ""])
    XCTAssertEqual(t.noted, [t.index(of: today)!])
    XCTAssertEqual(s.trackers[1].noted, [])
  }

  func testColourHex() {
    XCTAssertEqual(WidgetSummary.rgb("#8CE99A").map { [$0.r, $0.g, $0.b] }, [0x8C, 0xE9, 0x9A])
    XCTAssertNil(WidgetSummary.rgb("nope"))
  }
}
