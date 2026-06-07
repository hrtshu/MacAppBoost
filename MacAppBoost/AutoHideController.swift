import Cocoa

/// Owns the auto-hide state for a single target app and its window-corner
/// badge, driven by lifecycle hooks called from AppDelegate. When `shouldHide`
/// is on the app auto-hides on deactivation (handled in AppDelegate). The Dock
/// badge is managed separately by `DockBadgeController` and notified via
/// `onShouldHideChanged`.
final class AutoHideController {
  private let runningTargetApp: () -> NSRunningApplication?

  private var hideOverlay: PinOverlayWindow?
  private var appTracker: ApplicationTracker?

  var onShouldHideChanged: ((Bool) -> Void)?

  private(set) var shouldHide: Bool = false {
    didSet {
      if shouldHide {
        setupOverlay()
      } else {
        teardownOverlay()
      }
      onShouldHideChanged?(shouldHide)
    }
  }

  init(runningTargetApp: @escaping () -> NSRunningApplication?) {
    self.runningTargetApp = runningTargetApp
  }

  func toggle() {
    shouldHide.toggle()
  }

  func clear() {
    shouldHide = false
  }

  /// Applies the configured initial auto-hide state at startup.
  func applyInitialState(autoHide: Bool) {
    guard autoHide else { return }
    shouldHide = true
  }

  func targetActivated() {
    guard shouldHide else { return }
    ensureOverlaySetup()
    showOverlayForFocusedWindow()
  }

  func targetDeactivated() {
    guard shouldHide else { return }
    hideOverlay?.orderOut(nil)
  }

  func targetHidden() {
    hideOverlay?.orderOut(nil)
  }

  func targetUnhidden() {
    guard shouldHide else { return }
    ensureOverlaySetup()
    showOverlayForFocusedWindow()
  }

  /// Builds the overlay lazily when `shouldHide` was enabled (e.g. via config)
  /// while the app wasn't yet running, so `setupOverlay` had nothing to attach
  /// to. A no-op once the overlay exists.
  private func ensureOverlaySetup() {
    guard appTracker == nil else { return }
    setupOverlay()
  }

  private func setupOverlay() {
    guard let app = runningTargetApp() else { return }

    let overlay = PinOverlayWindow(symbolName: "eye.slash.fill", text: "Auto-hide", withBackground: true)
    hideOverlay = overlay

    appTracker = ApplicationTracker(processIdentifier: app.processIdentifier) { [weak self] in
      self?.refreshOverlayPosition()
    }

    refreshOverlayPosition()
    if !app.isHidden {
      overlay.orderFront(nil)
    }
  }

  private func teardownOverlay() {
    hideOverlay?.orderOut(nil)
    hideOverlay = nil
    appTracker = nil
  }

  private func showOverlayForFocusedWindow() {
    guard let overlay = hideOverlay, let tracker = appTracker else { return }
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
    guard let overlay = hideOverlay else { return }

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
