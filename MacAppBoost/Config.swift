import Cocoa

struct TargetApp: Decodable {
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

/// JSON config: `{ "apps": [ { "path": "..." }, ... ] }`. App N (1-indexed in
/// the array) is bound to digit N for N=1..9; the 10th app is bound to digit 0.
/// Apps beyond the 10th are ignored.
private struct Config: Decodable {
  let apps: [TargetApp]
}

private let configPath = "~/.config/mac-app-boost/config.json"

private func loadTargetApps() -> [Int: TargetApp] {
  let expandedPath = (configPath as NSString).expandingTildeInPath
  guard let data = FileManager.default.contents(atPath: expandedPath),
    let config = try? JSONDecoder().decode(Config.self, from: data)
  else {
    return [:]
  }
  var result: [Int: TargetApp] = [:]
  for (index, app) in config.apps.enumerated() {
    let digit: Int
    switch index {
    case 0...8: digit = index + 1  // apps 1–9 → digits 1–9
    case 9: digit = 0              // 10th app → digit 0
    default: continue              // ignore apps beyond the 10th
    }
    result[digit] = app
  }
  return result
}

let targetApps: [Int: TargetApp] = loadTargetApps()

func runningApp(withBundleIdentifier bundleId: String) -> NSRunningApplication? {
  NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == bundleId }
}
