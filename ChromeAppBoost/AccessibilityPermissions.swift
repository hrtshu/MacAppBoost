import Cocoa

func checkAccessibilityPermissions() {
  guard !AXIsProcessTrusted() else { return }
  let alert = NSAlert()
  alert.messageText = "ChromeAppBoost にアクセシビリティ権限が必要です"
  alert.informativeText = "システム設定 > プライバシーとセキュリティ > アクセシビリティ で許可してください。"
  alert.alertStyle = .warning
  alert.addButton(withTitle: "設定を開く")
  alert.addButton(withTitle: "キャンセル")
  alert.window.level = .floating
  if alert.runModal() == .alertFirstButtonReturn {
    let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
    NSWorkspace.shared.open(url)
  }
}
