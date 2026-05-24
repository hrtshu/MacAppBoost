import Cocoa
import Magnet

let targetAppPath = "~/Applications/Chrome Apps.localized/Slack.app"
let targetAppURL = URL(fileURLWithPath: (targetAppPath as NSString).expandingTildeInPath)

class AppDelegate: NSObject, NSApplicationDelegate {
  private var targetBundleIdentifier: String?
  private var hideHotKey: HotKey?

  @objc
  func activateOrLaunchTargetApp() {
    if let bundleId = targetBundleIdentifier,
       let app = NSWorkspace.shared.runningApplications.first(where: {
         $0.bundleIdentifier == bundleId
       })
    {
      if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundleId {
        app.hide()
      } else {
        app.activate()
      }
      return
    }

    NSWorkspace.shared.openApplication(
      at: targetAppURL,
      configuration: NSWorkspace.OpenConfiguration()
    ) { _, error in
      if let error = error {
        print("Failed to launch app at \(targetAppURL.path). Error: \(error)")
      }
    }
  }

  @objc
  func hideTargetApp() {
    guard let bundleId = targetBundleIdentifier,
          let app = NSWorkspace.shared.runningApplications.first(where: {
            $0.bundleIdentifier == bundleId
          })
    else { return }
    app.hide()
  }

  @objc
  func handleAppActivation(_ notification: Notification) {
    guard let bundleId = targetBundleIdentifier,
          let activatedApp = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
    else { return }
    if activatedApp.bundleIdentifier == bundleId {
      registerHideHotKey()
    } else {
      unregisterHideHotKey()
    }
  }

  private func registerHideHotKey() {
    guard hideHotKey == nil else { return }
    let combo = KeyCombo(key: .w, cocoaModifiers: [.command])
    let hotKey = HotKey(
      identifier: "CommandW", keyCombo: combo, target: self,
      action: #selector(hideTargetApp)
    )
    hotKey.register()
    hideHotKey = hotKey
  }

  private func unregisterHideHotKey() {
    hideHotKey?.unregister()
    hideHotKey = nil
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    targetBundleIdentifier = Bundle(url: targetAppURL)?.bundleIdentifier
    if targetBundleIdentifier == nil {
      print("Warning: failed to resolve bundle identifier for \(targetAppURL.path).")
    }

    let keyCombo = KeyCombo(key: .one, cocoaModifiers: [.command, .option])
    HotKey(
      identifier: "CommandOption1", keyCombo: keyCombo, target: self,
      action: #selector(activateOrLaunchTargetApp)
    ).register()

    NSWorkspace.shared.notificationCenter.addObserver(
      self,
      selector: #selector(handleAppActivation(_:)),
      name: NSWorkspace.didActivateApplicationNotification,
      object: nil
    )

    if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == targetBundleIdentifier {
      registerHideHotKey()
    }
  }
}

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
