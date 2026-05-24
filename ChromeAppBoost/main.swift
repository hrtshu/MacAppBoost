import Cocoa
import Magnet

let targetBundleIdentifier = "com.google.Chrome.app.olfhlneimlaghajmefcfpfeenddkojnf"

class AppDelegate: NSObject, NSApplicationDelegate {
  @objc
  func activateOrLaunchTargetApp() {
    if let app = NSWorkspace.shared.runningApplications.first(where: {
      $0.bundleIdentifier == targetBundleIdentifier
    }) {
      if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == targetBundleIdentifier {
        app.hide()
      } else {
        app.activate()
      }
      return
    }

    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: targetBundleIdentifier) else {
      print("Failed to find application with bundle identifier \(targetBundleIdentifier).")
      return
    }
    NSWorkspace.shared.openApplication(
      at: url,
      configuration: NSWorkspace.OpenConfiguration()
    ) { _, error in
      if let error = error {
        print("Failed to launch app at \(url.path). Error: \(error)")
      }
    }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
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
