import Cocoa

/// Owns the pin state and its visual feedback (window-corner badge + dock-icon badge),
/// driven by lifecycle hooks called from AppDelegate.
final class PinController {
  private let targetAppName: String
  private let runningTargetApp: () -> NSRunningApplication?

  private var pinOverlay: PinOverlayWindow?
  private var appTracker: ApplicationTracker?
  private var dockOverlay: PinOverlayWindow?
  private var dockTracker: DockTracker?

  private(set) var isPinned: Bool = false {
    didSet {
      if isPinned {
        setupOverlays()
      } else {
        teardownOverlays()
      }
    }
  }

  init(targetAppName: String, runningTargetApp: @escaping () -> NSRunningApplication?) {
    self.targetAppName = targetAppName
    self.runningTargetApp = runningTargetApp
  }

  func toggle() {
    isPinned.toggle()
  }

  func clear() {
    isPinned = false
  }

  func targetActivated() {
    guard isPinned else { return }
    showOverlayForFocusedWindow()
  }

  func targetDeactivated() {
    guard isPinned else { return }
    pinOverlay?.orderOut(nil)
  }

  func targetHidden() {
    pinOverlay?.orderOut(nil)
  }

  func targetUnhidden() {
    guard isPinned else { return }
    showOverlayForFocusedWindow()
  }

  private func setupOverlays() {
    guard let app = runningTargetApp() else { return }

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

    dockTracker = DockTracker(appName: targetAppName) { [weak self] frame in
      self?.updateDockOverlay(itemFrame: frame)
    }
  }

  private func teardownOverlays() {
    pinOverlay?.orderOut(nil)
    pinOverlay = nil
    appTracker = nil
    dockOverlay?.orderOut(nil)
    dockOverlay = nil
    dockTracker = nil
  }

  private func showOverlayForFocusedWindow() {
    guard let overlay = pinOverlay, let tracker = appTracker else { return }
    tracker.refresh()
    guard let axWindow = tracker.focusedWindow else { return }
    updateOverlayPosition(for: axWindow)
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

  private func updateDockOverlay(itemFrame: CGRect?) {
    guard let overlay = dockOverlay else { return }
    guard let itemFrame = itemFrame, let primary = NSScreen.screens.first else {
      overlay.orderOut(nil)
      return
    }
    let primaryHeight = primary.frame.height
    let nsItemX = itemFrame.minX
    let nsItemY = primaryHeight - itemFrame.maxY
    let overlayWidth = overlay.frame.width
    let overlayHeight = overlay.frame.height
    let nsX = nsItemX + (itemFrame.width - overlayWidth) / 2
    let nsY = nsItemY + (itemFrame.height - overlayHeight) / 2
    overlay.setFrameOrigin(NSPoint(x: nsX, y: nsY))
    overlay.orderFront(nil)
  }
}
