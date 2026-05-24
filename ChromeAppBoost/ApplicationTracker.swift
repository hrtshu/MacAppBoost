import Cocoa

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
