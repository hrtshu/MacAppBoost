import Cocoa

/// Number of windows the app currently owns (visible + minimized).
func windowCount(of app: NSRunningApplication) -> Int {
  let appRef = AXUIElementCreateApplication(app.processIdentifier)
  var windowsRef: AnyObject?
  guard AXUIElementCopyAttributeValue(appRef, kAXWindowsAttribute as CFString, &windowsRef) == .success,
        let windows = windowsRef as? [AXUIElement]
  else { return 0 }
  return windows.count
}

/// Press the focused window's close button. Returns true if the press was
/// dispatched.
@discardableResult
func closeFocusedWindow(of app: NSRunningApplication) -> Bool {
  let appRef = AXUIElementCreateApplication(app.processIdentifier)
  var windowRef: AnyObject?
  guard AXUIElementCopyAttributeValue(appRef, kAXFocusedWindowAttribute as CFString, &windowRef) == .success,
        let window = windowRef
  else { return false }
  var closeButtonRef: AnyObject?
  guard AXUIElementCopyAttributeValue(window as! AXUIElement, kAXCloseButtonAttribute as CFString, &closeButtonRef) == .success,
        let closeButton = closeButtonRef
  else { return false }
  return AXUIElementPerformAction(closeButton as! AXUIElement, kAXPressAction as CFString) == .success
}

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
