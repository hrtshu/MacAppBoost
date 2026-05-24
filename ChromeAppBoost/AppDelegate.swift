import Cocoa
import Magnet

class AppDelegate: NSObject, NSApplicationDelegate {
  private var targetBundleIdentifier: String?
  private var hideHotKey: HotKey?
  private var pinHotKey: HotKey?
  private var pinOverlay: PinOverlayWindow?
  private var appTracker: ApplicationTracker?
  private var dockOverlay: PinOverlayWindow?
  private var dockTracker: DockTracker?
  private var isPinned: Bool = false {
    didSet {
      if isPinned {
        setupPinOverlay()
      } else {
        teardownPinOverlay()
      }
    }
  }

  @objc
  func activateOrLaunchTargetApp() {
    if let bundleId = targetBundleIdentifier,
       let app = NSWorkspace.shared.runningApplications.first(where: {
         $0.bundleIdentifier == bundleId
       })
    {
      if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundleId {
        if !isPinned {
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

  @objc
  func hideTargetApp() {
    if isPinned {
      togglePin()
      return
    }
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
    let isTarget = activatedApp.bundleIdentifier == bundleId
    if isTarget {
      registerHideHotKey()
      registerPinHotKey()
    } else {
      unregisterHideHotKey()
      unregisterPinHotKey()
    }
    guard isPinned else { return }
    if isTarget {
      showOverlayForFocusedWindow()
    } else {
      pinOverlay?.orderOut(nil)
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
  func handleAppHidden(_ notification: Notification) {
    guard let bundleId = targetBundleIdentifier,
          let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
          app.bundleIdentifier == bundleId
    else { return }
    pinOverlay?.orderOut(nil)
  }

  @objc
  func handleAppUnhidden(_ notification: Notification) {
    guard isPinned,
          let bundleId = targetBundleIdentifier,
          let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
          app.bundleIdentifier == bundleId
    else { return }
    showOverlayForFocusedWindow()
  }

  private func showOverlayForFocusedWindow() {
    guard let overlay = pinOverlay, let tracker = appTracker else { return }
    tracker.refresh()
    guard let axWindow = tracker.focusedWindow else { return }
    updateOverlayPosition(for: axWindow)
    overlay.orderFront(nil)
  }

  @objc
  func togglePin() {
    isPinned.toggle()
    if !isPinned {
      hideTargetApp()
    }
  }

  private func setupPinOverlay() {
    guard let bundleId = targetBundleIdentifier,
          let app = NSWorkspace.shared.runningApplications.first(where: {
            $0.bundleIdentifier == bundleId
          })
    else { return }

    let overlay = PinOverlayWindow(text: "📌 Pinned")
    pinOverlay = overlay

    appTracker = ApplicationTracker(processIdentifier: app.processIdentifier) { [weak self] in
      self?.refreshOverlayPosition()
    }

    refreshOverlayPosition()
    if !app.isHidden {
      overlay.orderFront(nil)
    }

    let dockBadge = PinOverlayWindow(
      text: "📌",
      fontSize: 20,
      withBackground: false,
      level: .statusBar
    )
    dockOverlay = dockBadge

    let appName = dockTitleForTarget()
    dockTracker = DockTracker(appName: appName) { [weak self] frame in
      self?.updateDockOverlay(itemFrame: frame)
    }
  }

  private func teardownPinOverlay() {
    pinOverlay?.orderOut(nil)
    pinOverlay = nil
    appTracker = nil
    dockOverlay?.orderOut(nil)
    dockOverlay = nil
    dockTracker = nil
  }

  private func dockTitleForTarget() -> String {
    let bundle = Bundle(url: targetAppURL)
    if let name = bundle?.localizedInfoDictionary?["CFBundleDisplayName"] as? String, !name.isEmpty {
      return name
    }
    if let name = bundle?.infoDictionary?["CFBundleDisplayName"] as? String, !name.isEmpty {
      return name
    }
    if let name = bundle?.infoDictionary?["CFBundleName"] as? String, !name.isEmpty {
      return name
    }
    return (targetAppURL.lastPathComponent as NSString).deletingPathExtension
  }

  private func updateDockOverlay(itemFrame: CGRect?) {
    guard let overlay = dockOverlay else { return }
    guard let itemFrame = itemFrame, let primary = NSScreen.screens.first else {
      overlay.orderOut(nil)
      return
    }
    let primaryHeight = primary.frame.height
    // Convert AX item frame to NSScreen coords and center the badge on the icon.
    let nsItemX = itemFrame.minX
    let nsItemY = primaryHeight - itemFrame.maxY
    let overlayWidth = overlay.frame.width
    let overlayHeight = overlay.frame.height
    let nsX = nsItemX + (itemFrame.width - overlayWidth) / 2
    let nsY = nsItemY + (itemFrame.height - overlayHeight) / 2
    overlay.setFrameOrigin(NSPoint(x: nsX, y: nsY))
    overlay.orderFront(nil)
  }

  private func refreshOverlayPosition() {
    guard let axWindow = appTracker?.focusedWindow else { return }
    updateOverlayPosition(for: axWindow)
  }

  private func updateOverlayPosition(for axWindow: AXUIElement) {
    guard let overlay = pinOverlay else { return }

    var posRef: AnyObject?
    var sizeRef: AnyObject?
    guard AXUIElementCopyAttributeValue(axWindow, kAXPositionAttribute as CFString, &posRef) == .success,
          AXUIElementCopyAttributeValue(axWindow, kAXSizeAttribute as CFString, &sizeRef) == .success,
          let axPos = posRef, let axSize = sizeRef
    else { return }
    var pos = CGPoint.zero
    var size = CGSize.zero
    guard AXValueGetValue(axPos as! AXValue, .cgPoint, &pos),
          AXValueGetValue(axSize as! AXValue, .cgSize, &size)
    else { return }

    guard let primary = NSScreen.screens.first else { return }
    let primaryHeight = primary.frame.height

    let margin: CGFloat = 8
    let overlayWidth = overlay.frame.width
    let overlayHeight = overlay.frame.height

    // Top-right of the target window in AX coords (top-left origin of primary).
    let overlayAXX = pos.x + size.width - overlayWidth - margin
    let overlayAXY = pos.y + margin

    // Convert to NSScreen coords (bottom-left origin of primary).
    let nsX = overlayAXX
    let nsY = primaryHeight - overlayAXY - overlayHeight

    overlay.setFrameOrigin(NSPoint(x: nsX, y: nsY))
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

    if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == targetBundleIdentifier {
      registerHideHotKey()
      registerPinHotKey()
    }
  }
}
