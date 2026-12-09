import Foundation

/// The summary the app writes for its widgets (chantier 12, spec « Le
/// résumé partagé »): the theme's colours, the words in the app's language,
/// and the open trackers in the app's order, each with its days from
/// Dec 25 of last year to Dec 31. Absent: no session (« Ouvrez Dian Dian »).
/// Lot 2: the account it belongs to, each tracker's whole legend and which
/// of yesterday and today have a comment; the gestures made on widget 5 are
/// laid over it at every load, until the app takes them.
///
/// Days are calendar days: every date here is year/month/day components,
/// counted on a gregorian calendar in UTC — never seconds, whose days are not
/// all 24 hours long where the clocks change.
struct WidgetSummary: Decodable {
  static let key = "dd_widget_summary"
  static let appGroup = "group.app.mydiandian"
  static let version = 1

  struct Theme: Decodable {
    let shell, border, text, accent, dotEmpty, dotBorder: String
  }

  struct Colour: Decodable {
    let c: String
    let l: String
    let id: String?
  }

  struct Tracker: Decodable, Identifiable {
    let id: String
    let name: String
    let cycle: Bool
    let daily: Bool
    var colors: [Colour]
    let from: String
    var days: [Int]
    /// Its legend, every colour in order (widget 5's buttons).
    let legend: [Colour]
    /// The places in [days] of yesterday and today when they have a comment.
    let noted: [Int]
    /// [from] read once: the year widget asks for 372 days (final review, m10).
    let start: Date?

    private enum CodingKeys: String, CodingKey { case id, name, cycle, daily, colors, from, days, legend, noted }

    init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      id = try c.decode(String.self, forKey: .id)
      name = try c.decode(String.self, forKey: .name)
      cycle = try c.decode(Bool.self, forKey: .cycle)
      daily = try c.decode(Bool.self, forKey: .daily)
      colors = try c.decode([Colour].self, forKey: .colors)
      from = try c.decode(String.self, forKey: .from)
      days = try c.decode([Int].self, forKey: .days)
      legend = try c.decodeIfPresent([Colour].self, forKey: .legend) ?? []
      noted = try c.decodeIfPresent([Int].self, forKey: .noted) ?? []
      start = WidgetSummary.parse(from).flatMap(WidgetSummary.date)
    }

    /// A gesture of widget 5 laid over: the day cleared, or set to [colour]
    /// — a colour new to the tracker comes with its legend's label.
    mutating func apply(_ gesture: Gestures.Entry) {
      guard let day = WidgetSummary.parse(gesture.day), let i = index(of: day) else { return }
      guard let c = gesture.c else { return days[i] = -1 }
      if let known = colors.firstIndex(where: { $0.c.uppercased() == c.uppercased() }) { return days[i] = known }
      let label = legend.first(where: { $0.id == gesture.l }) ?? legend.first(where: { $0.c.uppercased() == c.uppercased() })
      colors.append(Colour(c: c.uppercased(), l: label?.l ?? "", id: label?.id))
      days[i] = colors.count - 1
    }

    /// The day's place in [days]; nil outside them.
    func index(of day: DateComponents) -> Int? {
      guard let start, let d = WidgetSummary.date(day), let n = WidgetSummary.utc.dateComponents([.day], from: start, to: d).day,
            n >= 0, n < days.count else {
        return nil
      }
      return n
    }

    /// The day's colour, an index into [colors]; nil for no dot.
    func color(on day: DateComponents) -> Int? {
      guard let i = index(of: day), days[i] >= 0, days[i] < colors.count else { return nil }
      return days[i]
    }
  }

  /// The words: lists (weekdays, months, their letters) and texts.
  struct Words: Decodable {
    let lists: [String: [String]]
    let texts: [String: String]
    let zeroIsOne: Bool

    private struct Key: CodingKey {
      let stringValue: String
      init?(stringValue: String) { self.stringValue = stringValue }
      var intValue: Int? { nil }
      init?(intValue: Int) { nil }
    }

    init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: Key.self)
      var lists: [String: [String]] = [:]
      var texts: [String: String] = [:]
      var zeroIsOne = true
      for key in c.allKeys {
        if let list = try? c.decode([String].self, forKey: key) {
          lists[key.stringValue] = list
        } else if let text = try? c.decode(String.self, forKey: key) {
          texts[key.stringValue] = text
        } else if key.stringValue == "zeroIsOne", let flag = try? c.decode(Bool.self, forKey: key) {
          zeroIsOne = flag
        }
      }
      self.lists = lists
      self.texts = texts
      self.zeroIsOne = zeroIsOne
    }
  }

  let v: Int
  let account: String?
  let theme: Theme
  let wordsTable: Words
  private(set) var trackers: [Tracker]

  private enum CodingKeys: String, CodingKey {
    case v, account, theme, trackers
    case wordsTable = "words"
  }

  /// The summary in the App Group, its account's gestures laid over it in
  /// tap order; nil when absent, unreadable or newer.
  static func load(defaults: UserDefaults? = UserDefaults(suiteName: appGroup)) -> WidgetSummary? {
    guard let text = defaults?.string(forKey: key), let data = text.data(using: .utf8),
          var summary = try? JSONDecoder().decode(WidgetSummary.self, from: data), summary.v == version
    else { return nil }
    if let account = summary.account {
      for gesture in Gestures.entries(defaults) where gesture.account == account {
        guard let i = summary.trackers.firstIndex(where: { $0.id == gesture.tracker }) else { continue }
        summary.trackers[i].apply(gesture)
      }
    }
    return summary
  }

  // MARK: Days

  /// Made once: the widgets ask it for every dot (final review, m10).
  static let utc: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
  }()

  /// Today's date where the phone is.
  static func today(now: Date = Date(), timeZone: TimeZone = .current) -> DateComponents {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = timeZone
    let d = c.dateComponents([.year, .month, .day], from: now)
    return DateComponents(year: d.year, month: d.month, day: d.day)
  }

  static func parse(_ ymd: String) -> DateComponents? {
    let parts = ymd.split(separator: "-").compactMap { Int($0) }
    guard parts.count == 3 else { return nil }
    return DateComponents(year: parts[0], month: parts[1], day: parts[2])
  }

  static func date(_ day: DateComponents) -> Date? {
    utc.date(from: DateComponents(year: day.year, month: day.month, day: day.day))
  }

  static func daysBetween(_ a: DateComponents, _ b: DateComponents) -> Int? {
    guard let x = date(a), let y = date(b) else { return nil }
    return utc.dateComponents([.day], from: x, to: y).day
  }

  static func adding(_ n: Int, to day: DateComponents) -> DateComponents {
    guard let d = date(day), let moved = utc.date(byAdding: .day, value: n, to: d) else { return day }
    let c = utc.dateComponents([.year, .month, .day], from: moved)
    return DateComponents(year: c.year, month: c.month, day: c.day)
  }

  /// 0 for Monday … 6 for Sunday.
  static func weekday(of day: DateComponents) -> Int {
    guard let d = date(day) else { return 0 }
    return (utc.component(.weekday, from: d) + 5) % 7
  }

  /// The week of [day], Monday to Sunday.
  static func week(of day: DateComponents) -> [DateComponents] {
    let monday = adding(-weekday(of: day), to: day)
    return (0..<7).map { adding($0, to: monday) }
  }

  /// The month of [day] in weeks, Monday first; nil before the 1st and
  /// after the last day.
  static func monthGrid(of day: DateComponents) -> [DateComponents?] {
    let first = DateComponents(year: day.year, month: day.month, day: 1)
    guard let d = date(first), let range = utc.range(of: .day, in: .month, for: d) else { return [] }
    var grid: [DateComponents?] = Array(repeating: nil, count: weekday(of: first))
    for n in range { grid.append(DateComponents(year: day.year, month: day.month, day: n)) }
    while grid.count % 7 != 0 { grid.append(nil) }
    return grid
  }

  // MARK: Trackers

  /// The chosen tracker; not chosen yet, gone, locked or of another account:
  /// the first open tracker that is not a Cycle.
  func tracker(id: String?) -> Tracker? {
    if let id, let chosen = trackers.first(where: { $0.id == id }) { return chosen }
    return trackers.first { !$0.cycle }
  }

  /// Widget 2's rows: the first four trackers that are not a Cycle.
  var listed: [Tracker] { Array(trackers.filter { !$0.cycle }.prefix(4)) }

  /// Widget 6: the « tous les jours » trackers (never a Cycle), and how many
  /// have their day.
  func lock(on day: DateComponents) -> (done: Int, total: Int) {
    let daily = trackers.filter { $0.daily && !$0.cycle }
    return (daily.filter { $0.color(on: day) != nil }.count, daily.count)
  }

  // MARK: Words

  func words(_ key: String) -> String { wordsTable.texts[key] ?? "" }

  func list(_ key: String) -> [String] { wordsTable.lists[key] ?? [] }

  private func item(_ key: String, _ i: Int) -> String {
    let l = list(key)
    return i >= 0 && i < l.count ? l[i] : ""
  }

  func weekdayIndex(of day: DateComponents) -> Int { Self.weekday(of: day) }

  /// A date from a pattern: {w}/{W} the weekday short/long, {m}/{M} the month
  /// short/long, {d} the day.
  func format(_ pattern: String, day: DateComponents) -> String {
    let w = Self.weekday(of: day)
    let m = (day.month ?? 1) - 1
    return pattern
      .replacingOccurrences(of: "{w}", with: item("w", w))
      .replacingOccurrences(of: "{W}", with: item("W", w))
      .replacingOccurrences(of: "{m}", with: item("m", m))
      .replacingOccurrences(of: "{M}", with: item("M", m))
      .replacingOccurrences(of: "{d}", with: String(day.day ?? 1))
  }

  /// `<key>One` or `<key>Many` with {n}: one for 1, and for 0 where the
  /// language says so.
  func plural(_ key: String, _ n: Int, _ more: [String: String] = [:]) -> String {
    let one = n == 1 || (n == 0 && wordsTable.zeroIsOne)
    var text = words(key + (one ? "One" : "Many")).replacingOccurrences(of: "{n}", with: String(n))
    for (k, v) in more { text = text.replacingOccurrences(of: "{\(k)}", with: v) }
    return text
  }

  // MARK: Colours

  static func rgb(_ hex: String) -> (r: Int, g: Int, b: Int)? {
    var s = hex
    if s.hasPrefix("#") { s.removeFirst() }
    guard s.count == 6, let v = Int(s, radix: 16) else { return nil }
    return ((v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF)
  }
}
