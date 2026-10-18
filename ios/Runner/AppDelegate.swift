import Flutter
import UIKit
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "com.artha.app/widget_native_sync",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { (call: FlutterMethodCall, result: @escaping FlutterResult) in
      if call.method == "syncAll" {
        guard let args = call.arguments as? [String: Any],
              let data = args["data"] as? [String: String] else {
          result(FlutterError(code: "INVALID_ARGS", message: "Data dictionary required", details: nil))
          return
        }
        AppDelegate.performWidgetNativeSync(data: data)
        result(true)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  static func performWidgetNativeSync(data: [String: String]) {
    let appGroup = "group.com.artha.artha"

    // 1. Direct atomic JSON file write to App Group Container
    if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) {
      let fileURL = containerURL.appendingPathComponent("artha_widget_data.json")
      if let jsonData = try? JSONSerialization.data(withJSONObject: data, options: [.prettyPrinted]) {
        try? jsonData.write(to: fileURL, options: [.atomic])
      }
    }

    // Dynamic bundle container check
    if let bundleId = Bundle.main.bundleIdentifier {
      let dynamicGroup = "group.\(bundleId)"
      if dynamicGroup != appGroup,
         let dynamicURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: dynamicGroup) {
        let fileURL = dynamicURL.appendingPathComponent("artha_widget_data.json")
        if let jsonData = try? JSONSerialization.data(withJSONObject: data, options: [.prettyPrinted]) {
          try? jsonData.write(to: fileURL, options: [.atomic])
        }
      }
    }

    // 2. UserDefaults suite with explicit disk synchronization
    if let defaults = UserDefaults(suiteName: appGroup) {
      for (k, v) in data {
        defaults.setValue(v, forKey: k)
      }
      defaults.synchronize()
    }

    // 3. Direct CFPreferences Set & Synchronize
    let groupCF = appGroup as CFString
    for (k, v) in data {
      CFPreferencesSetValue(k as CFString, v as CFPropertyList, groupCF, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }
    CFPreferencesSynchronize(groupCF, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)

    // 4. Batch reload all 5 WidgetKit timelines
    if #available(iOS 14.0, *) {
      WidgetCenter.shared.reloadAllTimelines()
    }
  }
}
