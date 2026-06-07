import Cocoa
import Magnet
import Sauce

/// Owns the global hot keys. Cmd+Opt+<openKey> hot keys are always active for
/// each configured key; Cmd+' (toggle auto-hide) is active while any target app
/// is frontmost, and Cmd+W is intercepted only while a target whose
/// closeBehavior is `.hide` is frontmost.
final class HotKeyManager: NSObject {
  var onActivateOrLaunch: ((String) -> Void)?
  var onHide: (() -> Void)?
  var onToggleAutoHide: (() -> Void)?

  private var activateHotKeys: [HotKey] = []
  private var hideHotKey: HotKey?
  private var toggleAutoHideHotKey: HotKey?

  func start(openKeys: [String]) {
    for openKey in openKeys {
      guard let combo = Self.activateKeyCombo(forKey: openKey) else {
        print("Warning: unknown openKey \"\(openKey)\" in config.")
        continue
      }
      let hotKey = HotKey(
        identifier: "CommandOption-\(openKey)",
        keyCombo: combo
      ) { [weak self] _ in
        self?.onActivateOrLaunch?(openKey)
      }
      hotKey.register()
      activateHotKeys.append(hotKey)
    }
  }

  /// Call when the frontmost app changes. `hideOnClose` controls whether Cmd+W
  /// is intercepted to hide the app; Cmd+' (toggle auto-hide) is active for any
  /// target.
  func setTargetFrontmost(_ frontmost: Bool, hideOnClose: Bool = false) {
    if frontmost {
      if hideOnClose {
        registerHide()
      } else {
        unregisterHide()
      }
      registerToggleAutoHide()
    } else {
      unregisterHide()
      unregisterToggleAutoHide()
    }
  }

  @objc private func handleHide() { onHide?() }
  @objc private func handleToggleAutoHide() { onToggleAutoHide?() }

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

  private func registerToggleAutoHide() {
    guard toggleAutoHideHotKey == nil else { return }
    let combo = KeyCombo(key: .quote, cocoaModifiers: [.command])
    let hotKey = HotKey(
      identifier: "CommandQuote", keyCombo: combo, target: self,
      action: #selector(handleToggleAutoHide)
    )
    hotKey.register()
    toggleAutoHideHotKey = hotKey
  }

  private func unregisterToggleAutoHide() {
    toggleAutoHideHotKey?.unregister()
    toggleAutoHideHotKey = nil
  }

  private static func activateKeyCombo(forKey openKey: String) -> KeyCombo? {
    guard let key = Key(character: openKey, virtualKeyCode: nil) else { return nil }
    return KeyCombo(key: key, cocoaModifiers: [.command, .option])
  }
}
