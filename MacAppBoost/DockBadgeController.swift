import Cocoa

/// Renders persistent overlays on a target app's Dock icon: a shortcut key
/// always (when the Dock is visible), and an auto-hide emoji in the corner when
/// the associated target currently auto-hides on deactivation.
final class DockBadgeController {
  private let openKey: String
  private let targetURL: URL
  private var keyOverlay: PinOverlayWindow?
  private var hideOverlay: PinOverlayWindow?
  private var tracker: DockTracker?
  private var lastIconFrame: CGRect?
  private var shouldHide: Bool = false

  init(openKey: String, targetURL: URL) {
    self.openKey = openKey
    self.targetURL = targetURL
  }

  func start() {
    keyOverlay = PinOverlayWindow(
      text: openKey.uppercased(),
      fontSize: 11,
      withBackground: true,
      paddingX: 4,
      paddingY: 1,
      level: .statusBar
    )
    hideOverlay = PinOverlayWindow(
      symbolName: "eye.slash.fill",
      pointSize: 8,
      withBackground: true,
      paddingX: 3,
      paddingY: 4,
      level: .statusBar
    )
    tracker = DockTracker(targetURL: targetURL) { [weak self] frame in
      self?.handleFrame(frame)
    }
  }

  func setShouldHide(_ shouldHide: Bool) {
    guard self.shouldHide != shouldHide else { return }
    self.shouldHide = shouldHide
    refreshHideOverlay()
  }

  private func handleFrame(_ frame: CGRect?) {
    lastIconFrame = frame
    guard let frame = frame else {
      keyOverlay?.orderOut(nil)
      hideOverlay?.orderOut(nil)
      return
    }
    positionKey(in: frame)
    refreshHideOverlay()
  }

  private func refreshHideOverlay() {
    guard let hideOverlay = hideOverlay else { return }
    if shouldHide, let frame = lastIconFrame {
      positionHide(in: frame)
      hideOverlay.orderFront(nil)
    } else {
      hideOverlay.orderOut(nil)
    }
  }

  /// Insets from the AX dock-item frame so badges sit inside the visible icon
  /// image (the AX frame is taller than the image because it includes
  /// surrounding hit-area / label padding).
  private static let insetXRatio: CGFloat = 0.16
  private static let insetYRatio: CGFloat = 0.24
  /// The hide badge sits closer to the right edge than the key does to the left.
  private static let hideInsetXRatio: CGFloat = 0.12

  private func positionKey(in iconFrame: CGRect) {
    guard let overlay = keyOverlay, let primary = NSScreen.screens.first else { return }
    let primaryHeight = primary.frame.height
    let nsIconX = iconFrame.minX
    let nsIconY = primaryHeight - iconFrame.maxY
    let overlayHeight = overlay.frame.height
    let insetX = iconFrame.width * Self.insetXRatio
    let insetY = iconFrame.height * Self.insetYRatio
    // Top-left corner, inset into the icon image.
    let nsX = nsIconX + insetX
    let nsY = nsIconY + iconFrame.height - overlayHeight - insetY
    overlay.setFrameOrigin(NSPoint(x: nsX, y: nsY))
    overlay.orderFront(nil)
  }

  private func positionHide(in iconFrame: CGRect) {
    guard let overlay = hideOverlay, let primary = NSScreen.screens.first else { return }
    let primaryHeight = primary.frame.height
    let nsIconX = iconFrame.minX
    let nsIconY = primaryHeight - iconFrame.maxY
    let overlayWidth = overlay.frame.width
    let overlayHeight = overlay.frame.height
    let insetX = iconFrame.width * Self.hideInsetXRatio
    let insetY = iconFrame.height * Self.insetYRatio
    // Top-right corner, inset into the icon image.
    let nsX = nsIconX + iconFrame.width - overlayWidth - insetX
    let nsY = nsIconY + iconFrame.height - overlayHeight - insetY
    overlay.setFrameOrigin(NSPoint(x: nsX, y: nsY))
  }
}
