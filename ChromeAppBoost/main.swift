import Cocoa
import Magnet

let targetAppPath = "~/Applications/Chrome Apps.localized/Slack.app"

class AppDelegate: NSObject, NSApplicationDelegate {
  private var targetBundleIdentifier: String?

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

    let url = URL(fileURLWithPath: targetAppPath)
    NSWorkspace.shared.openApplication(
      at: url,
      configuration: NSWorkspace.OpenConfiguration()
    ) { _, error in
      if let error = error {
        print("Failed to launch app at \(targetAppPath). Error: \(error)")
      }
    }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    targetBundleIdentifier = Bundle(url: URL(fileURLWithPath: targetAppPath))?.bundleIdentifier
    if targetBundleIdentifier == nil {
      print("Warning: failed to resolve bundle identifier for \(targetAppPath).")
    }

    let keyCombo = KeyCombo(key: .one, cocoaModifiers: [.command, .option])
    HotKey(
      identifier: "CommandOption1", keyCombo: keyCombo, target: self,
      action: #selector(activateOrLaunchTargetApp)
    ).register()
  }
}

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
