import Cocoa
import Magnet

/// Owns the global hot keys. Cmd+Opt+1 is always active; Cmd+W and Cmd+' are only
/// active while the target app is frontmost.
final class HotKeyManager: NSObject {
  var onActivateOrLaunch: (() -> Void)?
  var onHide: (() -> Void)?
  var onTogglePin: (() -> Void)?

  private var activateHotKey: HotKey?
  private var hideHotKey: HotKey?
  private var pinHotKey: HotKey?

  func start() {
    let combo = KeyCombo(key: .one, cocoaModifiers: [.command, .option])
    let hotKey = HotKey(
      identifier: "CommandOption1", keyCombo: combo, target: self,
      action: #selector(handleActivate)
    )
    hotKey.register()
    activateHotKey = hotKey
  }

  func setTargetFrontmost(_ frontmost: Bool) {
    if frontmost {
      registerHide()
      registerPin()
    } else {
      unregisterHide()
      unregisterPin()
    }
  }

  @objc private func handleActivate() { onActivateOrLaunch?() }
  @objc private func handleHide() { onHide?() }
  @objc private func handleTogglePin() { onTogglePin?() }

  private func registerHide() {
    guard hideHotKey == nil else { return }
    let combo = KeyCombo(key: .w, cocoaModifiers: [.command])
    let hotKey = HotKey(
      identifier: "CommandW", keyCombo: combo, target: self,
      action: #selector(handleHide)
    )
    hotKey.register()
    hideHotKey = hotKey
  }

  private func unregisterHide() {
    hideHotKey?.unregister()
    hideHotKey = nil
  }

  private func registerPin() {
    guard pinHotKey == nil else { return }
    let combo = KeyCombo(key: .quote, cocoaModifiers: [.command])
    let hotKey = HotKey(
      identifier: "CommandQuote", keyCombo: combo, target: self,
      action: #selector(handleTogglePin)
    )
    hotKey.register()
    pinHotKey = hotKey
  }

  private func unregisterPin() {
    pinHotKey?.unregister()
    pinHotKey = nil
  }
}
