import Cocoa
import Magnet

/// Owns the global hot keys. Cmd+Opt+<digit> hot keys are always active for
/// each configured digit; Cmd+W and Cmd+' are only active while one of the
/// target apps is frontmost.
final class HotKeyManager: NSObject {
  var onActivateOrLaunch: ((Int) -> Void)?
  var onHide: (() -> Void)?
  var onTogglePin: (() -> Void)?

  private var activateHotKeys: [HotKey] = []
  private var hideHotKey: HotKey?
  private var pinHotKey: HotKey?

  func start(digits: [Int]) {
    for digit in digits {
      guard let combo = Self.activateKeyCombo(forDigit: digit) else { continue }
      let hotKey = HotKey(
        identifier: "CommandOption\(digit)",
        keyCombo: combo
      ) { [weak self] _ in
        self?.onActivateOrLaunch?(digit)
      }
      hotKey.register()
      activateHotKeys.append(hotKey)
    }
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

  private static func activateKeyCombo(forDigit digit: Int) -> KeyCombo? {
    let modifiers: NSEvent.ModifierFlags = [.command, .option]
    switch digit {
    case 0: return KeyCombo(key: .zero, cocoaModifiers: modifiers)
    case 1: return KeyCombo(key: .one, cocoaModifiers: modifiers)
    case 2: return KeyCombo(key: .two, cocoaModifiers: modifiers)
    case 3: return KeyCombo(key: .three, cocoaModifiers: modifiers)
    case 4: return KeyCombo(key: .four, cocoaModifiers: modifiers)
    case 5: return KeyCombo(key: .five, cocoaModifiers: modifiers)
    case 6: return KeyCombo(key: .six, cocoaModifiers: modifiers)
    case 7: return KeyCombo(key: .seven, cocoaModifiers: modifiers)
    case 8: return KeyCombo(key: .eight, cocoaModifiers: modifiers)
    case 9: return KeyCombo(key: .nine, cocoaModifiers: modifiers)
    default: return nil
    }
  }
}
