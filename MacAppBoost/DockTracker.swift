import Cocoa

final class DockTracker {
  private let targetPath: String
  private var dockAppRef: AXUIElement?
  private var dockItem: AXUIElement?
  private var timer: Timer?
  private var lastReportedFrame: CGRect?
  private var lastReportedVisible: Bool?
  private let onChange: (CGRect?) -> Void

  init(targetURL: URL, onChange: @escaping (CGRect?) -> Void) {
    self.targetPath = targetURL.standardizedFileURL.path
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
      var urlRef: AnyObject?
      guard AXUIElementCopyAttributeValue(item, kAXURLAttribute as CFString, &urlRef) == .success,
            let raw = urlRef
      else { continue }
      let itemURL: URL?
      if let url = raw as? URL {
        itemURL = url
      } else if let nsURL = raw as? NSURL {
        itemURL = nsURL as URL
      } else {
        itemURL = nil
      }
      if itemURL?.standardizedFileURL.path == targetPath {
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
    for screen in NSScreen.screens {
      let screenFrame = screen.frame
      // Require full containment so a sliding-out item that straddles two
      // screens is treated as not visible the moment it crosses the edge.
      guard screenFrame.contains(nsRect) else { continue }
      // A visible Dock item is anchored to one of its screen's non-top edges
      // (bottom / left / right). When the Dock auto-hides, items that have
      // fully spilled into a neighbor screen end up far from any anchoring
      // edge, so all of these margins will exceed the item's own size.
      let bottomMargin = nsRect.minY - screenFrame.minY
      let leftMargin = nsRect.minX - screenFrame.minX
      let rightMargin = screenFrame.maxX - nsRect.maxX
      if bottomMargin <= nsRect.height
        || leftMargin <= nsRect.width
        || rightMargin <= nsRect.width
      {
        return true
      }
    }
    return false
  }

  deinit {
    timer?.invalidate()
  }
}
