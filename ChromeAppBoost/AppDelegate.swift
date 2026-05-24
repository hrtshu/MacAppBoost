import Cocoa

class AppDelegate: NSObject, NSApplicationDelegate {
  private var targetBundleIdentifier: String?
  private let hotKeys = HotKeyManager()
  private var pinController: PinController?

  func applicationDidFinishLaunching(_ notification: Notification) {
    checkAccessibilityPermissions()

    targetBundleIdentifier = Bundle(url: targetAppURL)?.bundleIdentifier
    if targetBundleIdentifier == nil {
      print("Warning: failed to resolve bundle identifier for \(targetAppURL.path).")
    }

    pinController = PinController(
      targetAppName: dockTitleForTarget(),
      runningTargetApp: { [weak self] in self?.runningTargetApp() }
    )

    hotKeys.onActivateOrLaunch = { [weak self] in self?.activateOrLaunchTargetApp() }
    hotKeys.onHide = { [weak self] in self?.hideTargetApp() }
    hotKeys.onTogglePin = { [weak self] in self?.togglePin() }
    hotKeys.start()

    let nc = NSWorkspace.shared.notificationCenter
    nc.addObserver(self, selector: #selector(handleAppActivation(_:)),
                   name: NSWorkspace.didActivateApplicationNotification, object: nil)
    nc.addObserver(self, selector: #selector(handleAppDeactivation(_:)),
                   name: NSWorkspace.didDeactivateApplicationNotification, object: nil)
    nc.addObserver(self, selector: #selector(handleAppTermination(_:)),
                   name: NSWorkspace.didTerminateApplicationNotification, object: nil)
    nc.addObserver(self, selector: #selector(handleAppHidden(_:)),
                   name: NSWorkspace.didHideApplicationNotification, object: nil)
    nc.addObserver(self, selector: #selector(handleAppUnhidden(_:)),
                   name: NSWorkspace.didUnhideApplicationNotification, object: nil)

    hotKeys.setTargetFrontmost(isTargetFrontmost)
  }

  private var isTargetFrontmost: Bool {
    NSWorkspace.shared.frontmostApplication?.bundleIdentifier == targetBundleIdentifier
  }

  private func runningTargetApp() -> NSRunningApplication? {
    guard let bundleId = targetBundleIdentifier else { return nil }
    return NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == bundleId }
  }

  private func activateOrLaunchTargetApp() {
    if let app = runningTargetApp() {
      if isTargetFrontmost {
        if pinController?.isPinned == false {
          app.hide()
        }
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

  private func hideTargetApp() {
    if pinController?.isPinned == true {
      togglePin()
      return
    }
    runningTargetApp()?.hide()
  }

  private func togglePin() {
    pinController?.toggle()
    if pinController?.isPinned == false {
      hideTargetApp()
    }
  }

  private func targetApp(from notification: Notification) -> NSRunningApplication? {
    guard let bundleId = targetBundleIdentifier,
          let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
          app.bundleIdentifier == bundleId
    else { return nil }
    return app
  }

  @objc
  private func handleAppActivation(_ notification: Notification) {
    guard let activatedApp = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
    else { return }
    let isTarget = activatedApp.bundleIdentifier == targetBundleIdentifier
    hotKeys.setTargetFrontmost(isTarget)
    if isTarget {
      pinController?.targetActivated()
    } else {
      pinController?.targetDeactivated()
    }
  }

  @objc
  private func handleAppDeactivation(_ notification: Notification) {
    guard let app = targetApp(from: notification),
          !app.isHidden,
          pinController?.isPinned == false
    else { return }
    app.hide()
  }

  @objc
  private func handleAppTermination(_ notification: Notification) {
    guard targetApp(from: notification) != nil else { return }
    pinController?.clear()
  }

  @objc
  private func handleAppHidden(_ notification: Notification) {
    guard targetApp(from: notification) != nil else { return }
    pinController?.targetHidden()
  }

  @objc
  private func handleAppUnhidden(_ notification: Notification) {
    guard targetApp(from: notification) != nil else { return }
    pinController?.targetUnhidden()
  }
}
