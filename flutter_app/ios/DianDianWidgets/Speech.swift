import Foundation

/// What VoiceOver reads (the summary's `a11y*` words).
extension WidgetSummary {
  private func fill(_ text: String, _ values: [String: String]) -> String {
    values.reduce(text) { $0.replacingOccurrences(of: "{\($1.key)}", with: $1.value) }
  }

  /// « Humeur, mercredi 9 décembre : Bien » / « … : pas encore colorié ».
  func dayLabel(_ t: Tracker, _ day: DateComponents) -> String {
    let date = format(words("dLong"), day: day)
    guard let c = t.color(on: day) else { return fill(words("a11yEmpty"), ["name": t.name, "date": date]) }
    let label = t.colors[c].l
    if label.isEmpty { return "\(t.name), \(date)" }
    return fill(words("a11yDay"), ["name": t.name, "date": date, "label": label])
  }

  /// The days of [today]'s month (or year) coloured up to today.
  func colouredDays(_ t: Tracker, today: DateComponents, wholeYear: Bool) -> Int {
    let start = DateComponents(year: today.year, month: wholeYear ? 1 : today.month, day: 1)
    guard let span = Self.daysBetween(start, today), span >= 0 else { return 0 }
    return (0...span).filter { t.color(on: Self.adding($0, to: start)) != nil }.count
  }

  func monthLabel(_ t: Tracker, today: DateComponents) -> String {
    let n = colouredDays(t, today: today, wholeYear: false)
    let month = list("M").indices.contains((today.month ?? 1) - 1) ? list("M")[(today.month ?? 1) - 1] : ""
    return plural("a11yMonth", n, ["name": t.name, "month": month])
  }

  func yearLabel(_ t: Tracker, today: DateComponents) -> String {
    plural("a11yYear", colouredDays(t, today: today, wholeYear: true), ["name": t.name, "year": String(today.year ?? 0)])
  }

  func lockLabel(today: DateComponents) -> String {
    let count = lock(on: today)
    if count.total == 0 { return words("nothing") }
    return plural("a11yLock", count.done, ["done": String(count.done), "total": String(count.total)])
  }

  /// The band's line: what is left, all done, or nothing to colour.
  func lockLine(today: DateComponents) -> String {
    let count = lock(on: today)
    if count.total == 0 { return words("nothing") }
    if count.done == count.total { return words("allDone") }
    return plural("left", count.total - count.done)
  }
}
