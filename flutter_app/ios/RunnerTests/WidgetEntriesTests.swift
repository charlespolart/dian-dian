import XCTest
@testable import Runner

// Chantier 12, lot 2: the App Group's entries, as Dart reads them (the
// gestures made on widget 5).
final class WidgetEntriesTests: XCTestCase {

  func testEntriesByPrefix() throws {
    let defaults = try XCTUnwrap(UserDefaults(suiteName: "test.widget.entries"))
    defer { defaults.removePersistentDomain(forName: "test.widget.entries") }
    defaults.set("{\"id\":\"a\"}", forKey: "dd_widget_gesture.a")
    defaults.set("{\"id\":\"b\"}", forKey: "dd_widget_gesture.b")
    defaults.set("{}", forKey: "dd_widget_summary")
    defaults.set(3, forKey: "dd_widget_gesture.n")
    XCTAssertEqual(
      WidgetLinksPlugin.entries(prefix: "dd_widget_gesture.", in: defaults),
      ["dd_widget_gesture.a": "{\"id\":\"a\"}", "dd_widget_gesture.b": "{\"id\":\"b\"}"])
    XCTAssertEqual(WidgetLinksPlugin.entries(prefix: "dd_widget_gesture.", in: nil), [:])
  }
}
