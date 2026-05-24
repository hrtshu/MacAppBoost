import Cocoa

struct TargetApp {
  let path: String

  var url: URL {
    URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
  }

  var bundle: Bundle? {
    Bundle(url: url)
  }

  var bundleIdentifier: String? {
    bundle?.bundleIdentifier
  }
}

/// Newline-separated list of app paths. Line N (1-indexed) is bound to digit N
/// for N=1..9; line 10 is bound to digit 0. Blank lines leave that digit
/// unbound.
private let configPath = "~/.config/mac-app-boost/apps"

private func loadTargetApps() -> [Int: TargetApp] {
  let expandedPath = (configPath as NSString).expandingTildeInPath
  guard let contents = try? String(contentsOfFile: expandedPath, encoding: .utf8) else {
    return [:]
  }
  var result: [Int: TargetApp] = [:]
  for (index, line) in contents.components(separatedBy: "\n").enumerated() {
    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { continue }
    let digit: Int
    switch index {
    case 0...8: digit = index + 1  // lines 1–9 → digits 1–9
    case 9: digit = 0              // line 10 → digit 0
    default: continue              // ignore lines beyond 10
    }
    result[digit] = TargetApp(path: trimmed)
  }
  return result
}

let targetApps: [Int: TargetApp] = loadTargetApps()

func runningApp(withBundleIdentifier bundleId: String) -> NSRunningApplication? {
  NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == bundleId }
}
