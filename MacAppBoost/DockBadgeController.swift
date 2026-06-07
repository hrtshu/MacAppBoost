import Cocoa

/// Renders persistent overlays on a target app's Dock icon: a shortcut key
/// always (when the Dock is visible), and a pin emoji in the corner when the
/// associated target is currently pinned.
final class DockBadgeController {
  private let openKey: String
  private let targetURL: URL
  private var keyOverlay: PinOverlayWindow?
  private var pinOverlay: PinOverlayWindow?
  private var tracker: DockTracker?
  private var lastIconFrame: CGRect?
  private var pinned: Bool = false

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
    pinOverlay = PinOverlayWindow(
      text: "📌",
      fontSize: 12,
      withBackground: false,
      level: .statusBar
    )
    tracker = DockTracker(targetURL: targetURL) { [weak self] frame in
      self?.handleFrame(frame)
    }
  }

  func setPinned(_ pinned: Bool) {
    guard self.pinned != pinned else { return }
    self.pinned = pinned
    refreshPinOverlay()
  }

  private func handleFrame(_ frame: CGRect?) {
    lastIconFrame = frame
    guard let frame = frame else {
      keyOverlay?.orderOut(nil)
      pinOverlay?.orderOut(nil)
      return
    }
    positionKey(in: frame)
    refreshPinOverlay()
  }

  private func refreshPinOverlay() {
    guard let pinOverlay = pinOverlay else { return }
    if pinned, let frame = lastIconFrame {
      positionPin(in: frame)
      pinOverlay.orderFront(nil)
    } else {
      pinOverlay.orderOut(nil)
    }
  }

  /// Insets from the AX dock-item frame so badges sit inside the visible icon
  /// image (the AX frame is taller than the image because it includes
  /// surrounding hit-area / label padding).
  private static let insetXRatio: CGFloat = 0.16
  private static let insetYRatio: CGFloat = 0.24
  /// The pin sits closer to the right edge than the key does to the left.
  private static let pinInsetXRatio: CGFloat = 0.12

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

  private func positionPin(in iconFrame: CGRect) {
    guard let overlay = pinOverlay, let primary = NSScreen.screens.first else { return }
    let primaryHeight = primary.frame.height
    let nsIconX = iconFrame.minX
    let nsIconY = primaryHeight - iconFrame.maxY
    let overlayWidth = overlay.frame.width
    let overlayHeight = overlay.frame.height
    let insetX = iconFrame.width * Self.pinInsetXRatio
    let insetY = iconFrame.height * Self.insetYRatio
    // Top-right corner, inset into the icon image.
    let nsX = nsIconX + iconFrame.width - overlayWidth - insetX
    let nsY = nsIconY + iconFrame.height - overlayHeight - insetY
    overlay.setFrameOrigin(NSPoint(x: nsX, y: nsY))
  }
}
