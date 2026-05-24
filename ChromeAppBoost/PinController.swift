import Cocoa

/// Owns the pin state for a single target app and its window-corner badge,
/// driven by lifecycle hooks called from AppDelegate. The Dock badge is
/// managed separately by `DockBadgeController` and notified via
/// `onPinChanged`.
final class PinController {
  private let runningTargetApp: () -> NSRunningApplication?

  private var pinOverlay: PinOverlayWindow?
  private var appTracker: ApplicationTracker?

  var onPinChanged: ((Bool) -> Void)?

  private(set) var isPinned: Bool = false {
    didSet {
      if isPinned {
        setupOverlay()
      } else {
        teardownOverlay()
      }
      onPinChanged?(isPinned)
    }
  }

  init(runningTargetApp: @escaping () -> NSRunningApplication?) {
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

  private func setupOverlay() {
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
  }

  private func teardownOverlay() {
    pinOverlay?.orderOut(nil)
    pinOverlay = nil
    appTracker = nil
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
}
