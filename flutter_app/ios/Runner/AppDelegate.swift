import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // The reminders (chantier 4, flutter_local_notifications): the app
    // answers the notification centre — a tap reaches it, and the app says
    // what shows while it is open (nothing: no reminder over the open app).
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // The home-screen widgets' links (chantier 12).
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "WidgetLinksPlugin") {
      WidgetLinksPlugin.register(with: registrar)
    }
  }
}
