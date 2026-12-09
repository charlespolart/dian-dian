import Flutter
import UIKit

/// The home-screen widgets' links (chantier 12): `mydiandian://widget/…`;
/// and, on a channel of their own, the widgets' entries in the App Group
/// (lot 2: the summary removed at a session's end, the gestures made on
/// widget 5 read and removed once the app's copy holds them).
/// home_widget only claims links carrying its own `homeWidget` item, so the
/// widgets' taps come here: the one that launched the app is kept for
/// `takeLaunch`, the later ones are sent as `opened`. Flutter's own deep
/// linking is off (Info.plist), so no route ever sees them.
final class WidgetLinksPlugin: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate {
  private var channel: FlutterMethodChannel?
  private var launch: URL?

  static func register(with registrar: FlutterPluginRegistrar) {
    let instance = WidgetLinksPlugin()
    let channel = FlutterMethodChannel(name: "app.mydiandian/widget_links", binaryMessenger: registrar.messenger())
    instance.channel = channel
    registrar.addMethodCallDelegate(instance, channel: channel)
    let entries = FlutterMethodChannel(name: "app.mydiandian/widgets", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: entries)
    registrar.addSceneDelegate(instance)
  }

  static let appGroup = "group.app.mydiandian"

  /// The App Group's string entries whose key starts with `prefix`.
  static func entries(prefix: String, in defaults: UserDefaults?) -> [String: String] {
    (defaults?.dictionaryRepresentation() ?? [:])
      .filter { $0.key.hasPrefix(prefix) }
      .compactMapValues { $0 as? String }
  }

  static func isWidgetLink(_ url: URL) -> Bool {
    url.scheme == "mydiandian" && url.host == "widget"
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "takeLaunch":
      result(launch?.absoluteString)
      launch = nil
    case "entries":
      let prefix = (call.arguments as? [String: Any])?["prefix"] as? String ?? ""
      result(Self.entries(prefix: prefix, in: UserDefaults(suiteName: Self.appGroup)))
    case "remove":
      // The summary at a session's end too: home_widget 0.9.4 would store
      // the null as NSNull, which UserDefaults refuses by killing the app.
      let keys = (call.arguments as? [String: Any])?["keys"] as? [String] ?? []
      let defaults = UserDefaults(suiteName: Self.appGroup)
      keys.forEach { defaults?.removeObject(forKey: $0) }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // A widget that launched the app.
  func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    guard let url = connectionOptions?.urlContexts.map(\.url).first(where: Self.isWidgetLink) else { return false }
    launch = url
    return true
  }

  // A widget tapped while the app runs.
  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    guard let url = URLContexts.map(\.url).first(where: Self.isWidgetLink) else { return false }
    channel?.invokeMethod("opened", arguments: url.absoluteString)
    return true
  }
}
