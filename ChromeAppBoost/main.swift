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

final class PinOverlayWindow: NSPanel {
  init(
    text: String,
    fontSize: CGFloat = 11,
    withBackground: Bool = true,
    level: NSWindow.Level = .floating
  ) {
    let label = NSTextField(labelWithString: text)
    label.font = .systemFont(ofSize: fontSize, weight: .semibold)
    label.textColor = .white
    label.alignment = .center
    label.sizeToFit()

    let paddingX: CGFloat = withBackground ? 10 : 0
    let paddingY: CGFloat = withBackground ? 5 : 0
    let width = label.frame.width + paddingX * 2
    let height = label.frame.height + paddingY * 2

    super.init(
      contentRect: NSRect(x: 0, y: 0, width: width, height: height),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    self.level = level
    self.isOpaque = false
    self.backgroundColor = .clear
    self.hasShadow = false
    self.ignoresMouseEvents = true
    self.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]

    let container = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
    if withBackground {
      container.wantsLayer = true
      container.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.7).cgColor
      container.layer?.cornerRadius = 6
    }

    label.frame = NSRect(x: paddingX, y: paddingY, width: label.frame.width, height: label.frame.height)
    container.addSubview(label)

    self.contentView = container
  }
}

final class ApplicationTracker {
  private let appRef: AXUIElement
  private var observer: AXObserver?
  private var trackedWindow: AXUIElement?
  private let onChange: () -> Void

  var focusedWindow: AXUIElement? { trackedWindow }

  init?(processIdentifier: pid_t, onChange: @escaping () -> Void) {
    self.appRef = AXUIElementCreateApplication(processIdentifier)
    self.onChange = onChange

    var rawObserver: AXObserver?
    guard AXObserverCreate(processIdentifier, ApplicationTracker.observerCallback, &rawObserver) == .success,
          let observer = rawObserver
    else { return nil }
    self.observer = observer

    let refcon = Unmanaged.passUnretained(self).toOpaque()
    AXObserverAddNotification(observer, appRef, kAXFocusedWindowChangedNotification as CFString, refcon)

    CFRunLoopAddSource(
      CFRunLoopGetMain(),
      AXObserverGetRunLoopSource(observer),
      .commonModes
    )

    attachWindowNotifications()
  }

  func refresh() {
    detachWindowNotifications()
    attachWindowNotifications()
  }

  private static let observerCallback: AXObserverCallback = { _, _, notification, refcon in
    guard let refcon = refcon else { return }
    let tracker = Unmanaged<ApplicationTracker>.fromOpaque(refcon).takeUnretainedValue()
    if (notification as String) == (kAXFocusedWindowChangedNotification as String) {
      tracker.detachWindowNotifications()
      tracker.attachWindowNotifications()
    }
    tracker.onChange()
  }

  private func attachWindowNotifications() {
    var windowRef: AnyObject?
    guard AXUIElementCopyAttributeValue(appRef, kAXFocusedWindowAttribute as CFString, &windowRef) == .success,
          let window = windowRef,
          let observer = observer
    else { return }
    let axWindow = window as! AXUIElement
    trackedWindow = axWindow
    let refcon = Unmanaged.passUnretained(self).toOpaque()
    AXObserverAddNotification(observer, axWindow, kAXMovedNotification as CFString, refcon)
    AXObserverAddNotification(observer, axWindow, kAXResizedNotification as CFString, refcon)
  }

  private func detachWindowNotifications() {
    guard let observer = observer, let window = trackedWindow else { return }
    AXObserverRemoveNotification(observer, window, kAXMovedNotification as CFString)
    AXObserverRemoveNotification(observer, window, kAXResizedNotification as CFString)
    trackedWindow = nil
  }

  deinit {
    detachWindowNotifications()
    guard let observer = observer else { return }
    AXObserverRemoveNotification(observer, appRef, kAXFocusedWindowChangedNotification as CFString)
    CFRunLoopRemoveSource(
      CFRunLoopGetMain(),
      AXObserverGetRunLoopSource(observer),
      .commonModes
    )
  }
}

final class DockTracker {
  private let appName: String
  private var dockAppRef: AXUIElement?
  private var dockItem: AXUIElement?
  private var timer: Timer?
  private var lastReportedFrame: CGRect?
  private var lastReportedVisible: Bool?
  private let onChange: (CGRect?) -> Void

  init(appName: String, onChange: @escaping (CGRect?) -> Void) {
    self.appName = appName
    self.onChange = onChange

    refreshDockApp()

    let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
      self?.tick()
    }
    RunLoop.main.add(timer, forMode: .common)
    self.timer = timer
    tick()
  }

  private func tick() {
    let frame = currentItemFrame()
    let visible: Bool
    if let frame = frame, isFrameVisible(frame) {
      visible = true
    } else {
      visible = false
    }
    if visible == lastReportedVisible && frame == lastReportedFrame {
      return
    }
    lastReportedVisible = visible
    lastReportedFrame = frame
    onChange(visible ? frame : nil)
  }

  private func refreshDockApp() {
    guard let dockApp = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first
    else {
      dockAppRef = nil
      dockItem = nil
      return
    }
    dockAppRef = AXUIElementCreateApplication(dockApp.processIdentifier)
    dockItem = nil
  }

  private func findDockItem() {
    guard let dockAppRef = dockAppRef else { return }
    var childrenRef: AnyObject?
    guard AXUIElementCopyAttributeValue(dockAppRef, kAXChildrenAttribute as CFString, &childrenRef) == .success,
          let children = childrenRef as? [AXUIElement],
          let list = children.first
    else {
      refreshDockApp()
      return
    }
    var itemsRef: AnyObject?
    guard AXUIElementCopyAttributeValue(list, kAXChildrenAttribute as CFString, &itemsRef) == .success,
          let items = itemsRef as? [AXUIElement]
    else { return }
    for item in items {
      var titleRef: AnyObject?
      if AXUIElementCopyAttributeValue(item, kAXTitleAttribute as CFString, &titleRef) == .success,
         let title = titleRef as? String, title == appName
      {
        dockItem = item
        return
      }
    }
    dockItem = nil
  }

  private func currentItemFrame() -> CGRect? {
    if dockItem == nil {
      findDockItem()
    }
    guard let item = dockItem else { return nil }
    var posRef: AnyObject?
    var sizeRef: AnyObject?
    guard AXUIElementCopyAttributeValue(item, kAXPositionAttribute as CFString, &posRef) == .success,
          AXUIElementCopyAttributeValue(item, kAXSizeAttribute as CFString, &sizeRef) == .success,
          let axPos = posRef, let axSize = sizeRef
    else {
      dockItem = nil
      return nil
    }
    var pos = CGPoint.zero
    var size = CGSize.zero
    guard AXValueGetValue(axPos as! AXValue, .cgPoint, &pos),
          AXValueGetValue(axSize as! AXValue, .cgSize, &size)
    else { return nil }
    return CGRect(origin: pos, size: size)
  }

  private func isFrameVisible(_ frame: CGRect) -> Bool {
    guard let primary = NSScreen.screens.first else { return false }
    let primaryHeight = primary.frame.height
    // AX (top-left origin) -> NSScreen (bottom-left origin of primary)
    let nsRect = NSRect(
      x: frame.minX,
      y: primaryHeight - frame.maxY,
      width: frame.width,
      height: frame.height
    )
    return NSScreen.screens.contains { $0.frame.intersects(nsRect) }
  }

  deinit {
    timer?.invalidate()
  }
}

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

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
