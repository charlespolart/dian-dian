import CoreText
import SwiftUI
import XCTest

// Chantier 12, task 5: the five widgets drawn at their iPhone sizes, in two
// themes and two languages, today empty and coloured. With
// WIDGET_RENDER_DIR set, each is written as a PNG to be looked at against
// the mock-ups.
@MainActor
final class WidgetRenderTests: XCTestCase {

  override class func setUp() {
    super.setUp()
    // The app's fonts, as the extension declares them (UIAppFonts): the test
    // host (Runner) leaves them to Flutter, which never registers them.
    let fonts = Bundle.main.bundleURL.appendingPathComponent("Frameworks/App.framework/flutter_assets/assets/fonts")
    for name in ["Silkscreen-Regular.ttf", "Silkscreen-Bold.ttf", "DotGothic16-Regular.ttf"] {
      CTFontManagerRegisterFontsForURL(fonts.appendingPathComponent(name) as CFURL, .process, nil)
    }
  }

  private let today = DateComponents(year: 2026, month: 12, day: 9)

  private static let fr: [String: Any] = [
    "w": ["lun.", "mar.", "mer.", "jeu.", "ven.", "sam.", "dim."],
    "W": ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"],
    "wl": ["L", "M", "M", "J", "V", "S", "D"],
    "m": ["janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."],
    "M": ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"],
    "ml": ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"],
    "dShort": "{w} {d}", "dMedium": "{w} {d} {m}", "dLong": "{W} {d} {M}",
    "toColour": "À colorier", "allDone": "Tout est colorié", "nothing": "Rien à colorier aujourd'hui",
    "leftOne": "{n} tracker à colorier", "leftMany": "{n} trackers à colorier",
    "noTracker": "Créez un tracker dans Dian Dian", "brand": "DIAN DIAN",
    "a11yDay": "{name}, {date}\u{00A0}: {label}", "a11yEmpty": "{name}, {date}\u{00A0}: pas encore colorié",
    "a11yMonthOne": "{name}, {month}\u{00A0}: {n} jour colorié", "a11yMonthMany": "{name}, {month}\u{00A0}: {n} jours coloriés",
    "a11yYearOne": "{name}, {year}\u{00A0}: {n} jour colorié", "a11yYearMany": "{name}, {year}\u{00A0}: {n} jours coloriés",
    "a11yLockOne": "{done} tracker sur {total} colorié aujourd'hui", "a11yLockMany": "{done} trackers sur {total} coloriés aujourd'hui",
    "zeroIsOne": true,
  ]

  private static let zh: [String: Any] = [
    "w": ["周一", "周二", "周三", "周四", "周五", "周六", "周日"],
    "W": ["星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"],
    "wl": ["一", "二", "三", "四", "五", "六", "日"],
    "m": ["1月", "2月", "3月", "4月", "5月", "6月", "7月", "8月", "9月", "10月", "11月", "12月"],
    "M": ["1月", "2月", "3月", "4月", "5月", "6月", "7月", "8月", "9月", "10月", "11月", "12月"],
    "ml": ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"],
    "dShort": "{d}日 {w}", "dMedium": "{m}{d}日 {w}", "dLong": "{M}{d}日 {W}",
    "toColour": "待涂色", "allDone": "全都涂好了", "nothing": "今天没有要涂的",
    "leftOne": "还有 {n} 个追踪器待涂色", "leftMany": "还有 {n} 个追踪器待涂色",
    "noTracker": "在 Dian Dian 里新建一个追踪器", "brand": "DIAN DIAN",
    "a11yDay": "{name}，{date}：{label}", "a11yEmpty": "{name}，{date}：还没涂色",
    "a11yMonthOne": "{name}，{month}：涂了 {n} 天", "a11yMonthMany": "{name}，{month}：涂了 {n} 天",
    "a11yYearOne": "{name}，{year}年：涂了 {n} 天", "a11yYearMany": "{name}，{year}年：涂了 {n} 天",
    "a11yLockOne": "今天涂好了 {done}/{total} 个追踪器", "a11yLockMany": "今天涂好了 {done}/{total} 个追踪器",
    "zeroIsOne": true,
  ]

  private static let defaultTheme = ["shell": "#FAF5EA", "border": "#D8CDB5", "text": "#6A6880", "accent": "#8080A8", "dotEmpty": "#EFE8D0", "dotBorder": "#D0C8B0"]
  private static let midnight = ["shell": "#222240", "border": "#3A3A58", "text": "#B0B0D0", "accent": "#7070C0", "dotEmpty": "#252548", "dotBorder": "#3A3A58"]

  /// Four trackers with a year of days up to yesterday (a few gaps), today
  /// coloured or not; the third occasional, the fourth with today empty.
  private func summary(theme: [String: String], words: [String: Any], names: [String], todayColoured: Bool) -> WidgetSummary {
    let todayIndex = 7 + 342
    func days(_ seed: Int, gaps: Int) -> [Int] {
      (0..<(7 + 365)).map { i in
        if i > todayIndex { return -1 }
        if i == todayIndex { return todayColoured ? 2 : -1 }
        return (i * 7 + seed) % gaps == 0 ? -1 : (i * 13 + seed) % 5
      }
    }
    let colors: [[String: Any]] = [
      ["c": "#FFEC99", "l": "Bof", "id": "l0"], ["c": "#FFD43B", "l": "Moyen", "id": "l1"], ["c": "#8CE99A", "l": "Bien", "id": "l2"],
      ["c": "#74C0FC", "l": "Calme", "id": "l3"], ["c": "#E599F7", "l": "Super", "id": "l4"],
    ]
    let trackers: [[String: Any]] = names.enumerated().map { i, name in
      var d = days(i, gaps: 9 + i)
      if i == 3 { d[todayIndex] = -1 }
      return ["id": "t\(i)", "name": name, "cycle": false, "daily": i != 2, "colors": colors, "from": "2025-12-25", "days": d]
    }
    let json: [String: Any] = ["v": 1, "theme": theme, "words": words, "trackers": trackers]
    return try! JSONDecoder().decode(WidgetSummary.self, from: JSONSerialization.data(withJSONObject: json))
  }

  private func render<V: View>(_ view: V, family: String, size: CGSize, theme: WidgetTheme?, name: String) {
    let framed = view
      .frame(width: size.width, height: size.height)
      .background {
        if let theme {
          RoundedRectangle(cornerRadius: 22).fill(theme.shell)
          RoundedRectangle(cornerRadius: 22).strokeBorder(theme.border, lineWidth: 1)
        } else {
          // The Lock Screen: no shell, the system's colours over a photo.
          RoundedRectangle(cornerRadius: size.width == size.height ? size.height / 2 : 8).fill(Color(white: 0.18))
        }
      }
      .environment(\.colorScheme, theme == nil ? .dark : .light)
    let renderer = ImageRenderer(content: framed)
    renderer.scale = 3
    guard let image = renderer.uiImage else { return XCTFail("\(name): no image") }
    XCTAssertEqual(image.size, size, name)
    if let dir = ProcessInfo.processInfo.environment["WIDGET_RENDER_DIR"], let png = image.pngData() {
      try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
      try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(family)-\(name).png"))
    }
  }

  func testRenders() {
    let small = CGSize(width: 170, height: 170), medium = CGSize(width: 364, height: 170), large = CGSize(width: 364, height: 382)
    let cases: [(String, [String: String], [String: Any], [String])] = [
      ("fr", Self.defaultTheme, Self.fr, ["Humeur", "Sommeil", "Sport", "Lecture"]),
      ("zh", Self.midnight, Self.zh, ["心情", "睡眠", "运动", "阅读"]),
    ]
    for (lang, theme, words, names) in cases {
      for coloured in [false, true] {
        let s = summary(theme: theme, words: words, names: names, todayColoured: coloured)
        let t = WidgetTheme(s)
        let n = "\(lang)-\(coloured ? "coloured" : "empty")"
        render(TodayView(summary: s, trackerId: "t0", today: today), family: "1-today", size: small, theme: t, name: n)
        render(TrackersView(summary: s, today: today), family: "2-trackers", size: medium, theme: t, name: n)
        render(MonthView(summary: s, trackerId: "t0", today: today), family: "3-month", size: small, theme: t, name: n)
        render(YearView(summary: s, trackerId: "t0", today: today), family: "4-year", size: large, theme: t, name: n)
        render(LockCircleView(summary: s, today: today), family: "6-lock-circle", size: CGSize(width: 72, height: 72), theme: nil, name: n)
        render(LockBandView(summary: s, today: today), family: "6-lock-band", size: CGSize(width: 172, height: 76), theme: nil, name: n)
      }
    }
    // An occasional tracker without today's dot: a plain empty dot, never dashed.
    let fr = summary(theme: Self.defaultTheme, words: Self.fr, names: ["Humeur", "Sommeil", "Migraine", "Lecture"], todayColoured: false)
    render(TodayView(summary: fr, trackerId: "t2", today: today), family: "1-today", size: small, theme: WidgetTheme(fr), name: "fr-occasional")
    // No session, no tracker.
    render(PlaceholderView(text: "Open Dian Dian", theme: .fallback), family: "0-placeholder", size: small, theme: .fallback, name: "session")
    let none = try! JSONDecoder().decode(WidgetSummary.self, from: JSONSerialization.data(withJSONObject: [
      "v": 1, "theme": Self.defaultTheme, "words": Self.fr, "trackers": [] as [Any],
    ] as [String: Any]))
    render(TodayView(summary: none, trackerId: nil, today: today), family: "1-today", size: small, theme: WidgetTheme(none), name: "no-tracker")
    render(TrackersView(summary: none, today: today), family: "2-trackers", size: medium, theme: WidgetTheme(none), name: "no-tracker")
    render(LockBandView(summary: none, today: today), family: "6-lock-band", size: CGSize(width: 172, height: 76), theme: nil, name: "no-tracker")
    render(LockCircleView(summary: none, today: today), family: "6-lock-circle", size: CGSize(width: 72, height: 72), theme: nil, name: "no-tracker")
  }

  /// SwiftUI builds its accessibility tree only for an app whose
  /// accessibility is on: turned on here, in the tests only, as
  /// AccessibilitySnapshot does (libAccessibility's switch).
  private static let accessibilityOn: Bool = {
    guard let lib = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW),
          let set = dlsym(lib, "_AXSApplicationAccessibilitySetEnabled") else { return false }
    unsafeBitCast(set, to: (@convention(c) (Bool) -> Void).self)(true)
    return true
  }()

  /// What VoiceOver finds in [view], hosted in a window: each element's label.
  private func spoken<V: View>(_ view: V, size: CGSize) -> [String] {
    XCTAssertTrue(Self.accessibilityOn)
    let host = UIHostingController(rootView: view.frame(width: size.width, height: size.height))
    let window = UIWindow(frame: CGRect(origin: .zero, size: size))
    window.rootViewController = host
    window.isHidden = false
    host.view.layoutIfNeeded()
    RunLoop.current.run(until: Date().addingTimeInterval(0.3))
    _ = host.view.accessibilityElementCount()
    RunLoop.current.run(until: Date().addingTimeInterval(0.3))
    var labels: [String] = []
    func walk(_ node: NSObject, depth: Int) {
      guard depth < 40 else { return }
      if node.isAccessibilityElement, let label = node.accessibilityLabel, !label.isEmpty { return labels.append(label) }
      let count = node.accessibilityElementCount()
      if count != NSNotFound, count > 0 {
        (0..<count).compactMap { node.accessibilityElement(at: $0) as? NSObject }.forEach { walk($0, depth: depth + 1) }
      } else if let children = node.accessibilityElements as? [NSObject], !children.isEmpty {
        children.forEach { walk($0, depth: depth + 1) }
      } else if let v = node as? UIView {
        v.subviews.forEach { walk($0, depth: depth + 1) }
      }
    }
    walk(host.view, depth: 0)
    window.isHidden = true
    return labels
  }

  func testTrackersHeaderIsTheDate() {
    // Final review, m5: VoiceOver reads widget 2's header as the date, as on
    // Android — never the date then seven letters.
    let s = summary(theme: Self.defaultTheme, words: Self.fr, names: ["Humeur", "Sommeil"], todayColoured: true)
    let labels = spoken(TrackersView(summary: s, today: today), size: CGSize(width: 364, height: 170))
    XCTAssertEqual(labels.first, "mercredi 9 décembre", "\(labels)")
    XCTAssertEqual(labels.count, 3, "\(labels)")
  }

  // MARK: Widget 5 (lot 2)

  private static let frColor: [String: Any] = fr.merging([
    "noColour": "Ajoutez des couleurs dans Dian Dian", "a11yPick": "Colorier\u{00A0}: {label}", "a11yPicked": "{label}, choisi",
    "a11yMore": "Toutes les couleurs, dans Dian Dian", "colourN": "Couleur {n}",
  ]) { $1 }

  private static let enColor: [String: Any] = fr.merging([
    "w": ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"],
    "W": ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"],
    "m": ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"],
    "M": ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"],
    "dShort": "{w} {d}", "dMedium": "{w}, {m} {d}", "dLong": "{W}, {M} {d}",
    "toColour": "To color in", "a11yDay": "{name}, {date}: {label}", "a11yEmpty": "{name}, {date}: not colored yet",
    "noColour": "Add colors in Dian Dian", "a11yPick": "Color in: {label}", "a11yPicked": "{label}, chosen",
    "a11yMore": "All the colors, in Dian Dian", "colourN": "Color {n}", "zeroIsOne": false,
  ]) { $1 }

  /// One tracker « Sport » with [n] colours in its legend (the third without
  /// a label), today the second colour or empty.
  private func colourSummary(theme: [String: String], words: [String: Any], n: Int, coloured: Bool, noted: Bool = false) -> WidgetSummary {
    let palette = ["#FFD43B", "#8CE99A", "#74C0FC", "#E599F7", "#FFA8A8", "#A5D8FF", "#B2F2BB"]
    let labels = ["Repos", "Séance", "", "Très très long libellé", "Compétition", "Marche", "Vélo"]
    let legend: [[String: Any]] = (0..<n).map { ["c": palette[$0], "l": labels[$0], "id": "l\($0)"] }
    var days = Array(repeating: -1, count: 7 + 365)
    if coloured && n > 1 { days[349] = 0 }
    let tracker: [String: Any] = [
      "id": "t0", "name": "Sport", "cycle": false, "daily": true, "colors": coloured && n > 1 ? [legend[1]] : [], "legend": legend,
      "from": "2025-12-25", "days": days, "noted": noted ? [349] : [],
    ]
    let json: [String: Any] = ["v": 1, "account": "u1", "theme": theme, "words": words, "trackers": [tracker]]
    return try! JSONDecoder().decode(WidgetSummary.self, from: JSONSerialization.data(withJSONObject: json))
  }

  func testColorWidget() {
    for (size, sizeName) in [(CGSize(width: 364, height: 170), "max"), (CGSize(width: 321, height: 148), "se")] {
      for (lang, theme, words) in [("fr", Self.defaultTheme, Self.frColor), ("en", Self.midnight, Self.enColor)] {
        for n in [3, 5, 7] {
          for coloured in [false, true] {
            let s = colourSummary(theme: theme, words: words, n: n, coloured: coloured)
            render(ColorView(summary: s, trackerId: "t0", today: today), family: "5-color", size: size, theme: WidgetTheme(s),
                   name: "\(sizeName)-\(lang)-\(n)-\(coloured ? "coloured" : "empty")")
          }
        }
        let none = colourSummary(theme: theme, words: words, n: 0, coloured: false)
        render(ColorView(summary: none, trackerId: "t0", today: today), family: "5-color", size: size, theme: WidgetTheme(none),
               name: "\(sizeName)-\(lang)-no-legend")
      }
    }
    let noted = colourSummary(theme: Self.defaultTheme, words: Self.frColor, n: 5, coloured: true, noted: true)
    render(ColorView(summary: noted, trackerId: "t0", today: today), family: "5-color", size: CGSize(width: 364, height: 170),
           theme: WidgetTheme(noted), name: "max-fr-noted")
    render(ColorView(summary: nil, trackerId: nil, today: today), family: "5-color", size: CGSize(width: 364, height: 170),
           theme: .fallback, name: "no-session")
  }

  func testColorWidgetSpeaks() {
    let s = colourSummary(theme: Self.defaultTheme, words: Self.frColor, n: 7, coloured: true)
    let labels = spoken(ColorView(summary: s, trackerId: "t0", today: today), size: CGSize(width: 364, height: 170))
    XCTAssertEqual(labels, [
      "Sport, mercredi 9 décembre\u{00A0}: Séance",
      "Colorier\u{00A0}: Repos", "Séance, choisi", "Colorier\u{00A0}: Couleur 3", "Colorier\u{00A0}: Très très long libellé",
      "Toutes les couleurs, dans Dian Dian",
    ])
  }

  func testLinks() {
    XCTAssertEqual(WidgetLinkURL.make("today", kind: "today", tracker: "t 1").absoluteString, "mydiandian://widget/today?w=today&t=t%201")
    XCTAssertEqual(WidgetLinkURL.make("list", kind: "lock").absoluteString, "mydiandian://widget/list?w=lock")
    XCTAssertEqual(WidgetLinkURL.make("day", kind: "color", tracker: "t0").absoluteString, "mydiandian://widget/day?w=color&t=t0")
  }
}
