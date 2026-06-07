import Cocoa

class AppDelegate: NSObject, NSApplicationDelegate {
  private let hotKeys = HotKeyManager()
  private var hideControllers: [String: AutoHideController] = [:]
  private var dockBadges: [String: DockBadgeController] = [:]
  private var targetsByBundleId: [String: TargetApp] = [:]

  func applicationDidFinishLaunching(_ notification: Notification) {
    checkAccessibilityPermissions()

    for target in targetApps {
      guard let bundleId = target.bundleIdentifier else {
        print("Warning: failed to resolve bundle identifier for \(target.url.path).")
        continue
      }

      let hideController = AutoHideController(
        runningTargetApp: { runningApp(withBundleIdentifier: bundleId) }
      )
      let badge = DockBadgeController(openKey: target.openKey, targetURL: target.url)
      hideController.onShouldHideChanged = { [weak badge] shouldHide in
        badge?.setShouldHide(shouldHide)
      }
      badge.start()
      hideController.applyInitialState(autoHide: target.autoHide)

      hideControllers[bundleId] = hideController
      dockBadges[bundleId] = badge
      targetsByBundleId[bundleId] = target
    }

    hotKeys.onActivateOrLaunch = { [weak self] openKey in
      self?.activateOrLaunchTarget(forOpenKey: openKey)
    }
    hotKeys.onHide = { [weak self] in self?.hideCurrentTarget() }
    hotKeys.onToggleAutoHide = { [weak self] in self?.toggleCurrentAutoHide() }
    hotKeys.start(openKeys: targetApps.map(\.openKey))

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

    let front = currentFrontTarget()
    hotKeys.setTargetFrontmost(
      front != nil,
      hideOnClose: front.map { targetsByBundleId[$0.bundleId]?.closeBehavior == .hide } ?? false
    )
  }

  private func currentFrontTarget() -> (bundleId: String, controller: AutoHideController)? {
    guard let bundleId = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
          let controller = hideControllers[bundleId]
    else { return nil }
    return (bundleId, controller)
  }

  private func activateOrLaunchTarget(forOpenKey openKey: String) {
    guard let target = targetApps.first(where: { $0.openKey == openKey }) else { return }

    if let bundleId = target.bundleIdentifier,
       let app = runningApp(withBundleIdentifier: bundleId),
       NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundleId,
       windowCount(of: app) > 0
    {
      // Already frontmost with at least one window: toggle it to hidden. When
      // frontmost but window-less, fall through to reopen a window.
      app.hide()
      return
    }

    // Not frontmost (or not running). openApplication both activates the app and
    // sends a reopen event, so a window appears even when the app currently has
    // none — the same behavior as clicking the Dock icon. NSRunningApplication
    // .activate() only brings existing windows forward and won't create one.
    NSWorkspace.shared.openApplication(
      at: target.url,
      configuration: NSWorkspace.OpenConfiguration()
    ) { app, error in
      if let error = error {
        print("Failed to open app at \(target.url.path). Error: \(error)")
        return
      }
      guard let app = app else { return }
      DispatchQueue.main.async {
        if windowCount(of: app) > 0 {
          centerWindow(of: app)
        } else {
          // Reopen-created window may not exist immediately; wait briefly.
          DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            centerWindow(of: app)
          }
        }
      }
    }
  }

  private func hideCurrentTarget() {
    guard let (bundleId, _) = currentFrontTarget() else { return }
    guard let app = runningApp(withBundleIdentifier: bundleId) else { return }
    if windowCount(of: app) > 1, closeFocusedWindow(of: app) {
      return
    }
    app.hide()
  }

  private func toggleCurrentAutoHide() {
    guard let (_, controller) = currentFrontTarget() else { return }
    // Only flip the state; the app stays visible until it next loses focus.
    controller.toggle()
  }

  private func notificationApp(_ notification: Notification) -> NSRunningApplication? {
    notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
  }

  @objc
  private func handleAppActivation(_ notification: Notification) {
    guard let activated = notificationApp(notification) else { return }
    let activatedBundleId = activated.bundleIdentifier
    let activatedTarget = activatedBundleId.flatMap { targetsByBundleId[$0] }
    hotKeys.setTargetFrontmost(
      activatedTarget != nil,
      hideOnClose: activatedTarget?.closeBehavior == .hide
    )
    for (bundleId, controller) in hideControllers {
      if bundleId == activatedBundleId {
        controller.targetActivated()
      } else {
        controller.targetDeactivated()
      }
    }
  }

  @objc
  private func handleAppDeactivation(_ notification: Notification) {
    guard let app = notificationApp(notification),
          let bundleId = app.bundleIdentifier,
          let controller = hideControllers[bundleId],
          !app.isHidden,
          controller.shouldHide
    else { return }
    app.hide()
  }

  @objc
  private func handleAppTermination(_ notification: Notification) {
    guard let bundleId = notificationApp(notification)?.bundleIdentifier,
          let controller = hideControllers[bundleId]
    else { return }
    controller.clear()
  }

  @objc
  private func handleAppHidden(_ notification: Notification) {
    guard let bundleId = notificationApp(notification)?.bundleIdentifier,
          let controller = hideControllers[bundleId]
    else { return }
    controller.targetHidden()
  }

  @objc
  private func handleAppUnhidden(_ notification: Notification) {
    guard let bundleId = notificationApp(notification)?.bundleIdentifier,
          let controller = hideControllers[bundleId]
    else { return }
    controller.targetUnhidden()
  }
}
