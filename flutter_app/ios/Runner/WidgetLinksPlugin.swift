import Flutter
import UIKit

/// The home-screen widgets' links (chantier 12): `mydiandian://widget/…`.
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
    registrar.addSceneDelegate(instance)
  }

  static func isWidgetLink(_ url: URL) -> Bool {
    url.scheme == "mydiandian" && url.host == "widget"
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "takeLaunch":
      result(launch?.absoluteString)
      launch = nil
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
