import Cocoa
import Magnet

let targetAppPath = "~/Applications/Chrome Apps.localized/Slack.app"
let targetAppURL = URL(fileURLWithPath: (targetAppPath as NSString).expandingTildeInPath)

func currentScreen() -> NSScreen? {
  let mouseLocation = NSEvent.mouseLocation
  return NSScreen.screens.first { NSMouseInRect(mouseLocation, $0.frame, false) }
    ?? NSScreen.main
}

func centerWindow(of app: NSRunningApplication) {
  let appRef = AXUIElementCreateApplication(app.processIdentifier)

  var windowRef: AnyObject?
  guard AXUIElementCopyAttributeValue(appRef, kAXFocusedWindowAttribute as CFString, &windowRef) == .success,
        let window = windowRef
  else { return }
  let axWindow = window as! AXUIElement

  var sizeRef: AnyObject?
  guard AXUIElementCopyAttributeValue(axWindow, kAXSizeAttribute as CFString, &sizeRef) == .success,
        let axSize = sizeRef
  else { return }
  var windowSize = CGSize.zero
  guard AXValueGetValue(axSize as! AXValue, .cgSize, &windowSize) else { return }

  guard let screen = currentScreen(),
        let primaryScreen = NSScreen.screens.first
  else { return }
  let visibleFrame = screen.visibleFrame
  // AX uses top-left origin of the primary display; NSScreen uses bottom-left.
  let screenTopLeftY = primaryScreen.frame.height - visibleFrame.maxY

  let centeredX = visibleFrame.minX + (visibleFrame.width - windowSize.width) / 2
  let centeredY = screenTopLeftY + (visibleFrame.height - windowSize.height) / 2
  let x = max(visibleFrame.minX, centeredX)
  let y = max(screenTopLeftY, centeredY)

  var point = CGPoint(x: x, y: y)
  guard let axPosition = AXValueCreate(.cgPoint, &point) else { return }
  AXUIElementSetAttributeValue(axWindow, kAXPositionAttribute as CFString, axPosition)
}

func checkAccessibilityPermissions() {
  guard !AXIsProcessTrusted() else { return }
  let alert = NSAlert()
  alert.messageText = "ChromeAppBoost にアクセシビリティ権限が必要です"
  alert.informativeText = "システム設定 > プライバシーとセキュリティ > アクセシビリティ で許可してください。"
  alert.alertStyle = .warning
  alert.addButton(withTitle: "設定を開く")
  alert.addButton(withTitle: "キャンセル")
  alert.window.level = .floating
  if alert.runModal() == .alertFirstButtonReturn {
    let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
    NSWorkspace.shared.open(url)
  }
}

class AppDelegate: NSObject, NSApplicationDelegate {
  private var targetBundleIdentifier: String?
  private var hideHotKey: HotKey?
  private var pinHotKey: HotKey?
  private var isPinned: Bool = false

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
        centerWindow(of: app)
        app.activate()
      }
      return
    }

    NSWorkspace.shared.openApplication(
      at: targetAppURL,
      configuration: NSWorkspace.OpenConfiguration()
    ) { app, error in
      if let error = error {
        print("Failed to launch app at \(targetAppURL.path). Error: \(error)")
        return
      }
      guard let app = app else { return }
      // Window may not exist immediately after launch; wait briefly.
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
        centerWindow(of: app)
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
      registerPinHotKey()
    } else {
      unregisterHideHotKey()
      unregisterPinHotKey()
    }
  }

  @objc
  func handleAppDeactivation(_ notification: Notification) {
    guard let bundleId = targetBundleIdentifier,
          let deactivatedApp = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
          deactivatedApp.bundleIdentifier == bundleId,
          !deactivatedApp.isHidden,
          !isPinned
    else { return }
    deactivatedApp.hide()
  }

  @objc
  func handleAppTermination(_ notification: Notification) {
    guard let bundleId = targetBundleIdentifier,
          let terminatedApp = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
          terminatedApp.bundleIdentifier == bundleId
    else { return }
    isPinned = false
  }

  @objc
  func togglePin() {
    isPinned.toggle()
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

  private func registerPinHotKey() {
    guard pinHotKey == nil else { return }
    let combo = KeyCombo(key: .quote, cocoaModifiers: [.command])
    let hotKey = HotKey(
      identifier: "CommandQuote", keyCombo: combo, target: self,
      action: #selector(togglePin)
    )
    hotKey.register()
    pinHotKey = hotKey
  }

  private func unregisterPinHotKey() {
    pinHotKey?.unregister()
    pinHotKey = nil
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    checkAccessibilityPermissions()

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
    NSWorkspace.shared.notificationCenter.addObserver(
      self,
      selector: #selector(handleAppDeactivation(_:)),
      name: NSWorkspace.didDeactivateApplicationNotification,
      object: nil
    )
    NSWorkspace.shared.notificationCenter.addObserver(
      self,
      selector: #selector(handleAppTermination(_:)),
      name: NSWorkspace.didTerminateApplicationNotification,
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
