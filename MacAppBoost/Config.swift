import Cocoa

struct TargetApp: Decodable {
  let path: String
  /// Single key bound to Cmd+Opt+<openKey> to activate/launch this app.
  let openKey: String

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

/// JSON config: `{ "apps": [ { "path": "...", "openKey": "s" }, ... ] }`. Each
/// app's `openKey` is bound to Cmd+Opt+<openKey>.
private struct Config: Decodable {
  let apps: [TargetApp]
}

private let configPath = "~/.config/mac-app-boost/config.json"

private func loadTargetApps() -> [TargetApp] {
  let expandedPath = (configPath as NSString).expandingTildeInPath
  guard let data = FileManager.default.contents(atPath: expandedPath),
    let config = try? JSONDecoder().decode(Config.self, from: data)
  else {
    return []
  }
  return config.apps
}

let targetApps: [TargetApp] = loadTargetApps()

func runningApp(withBundleIdentifier bundleId: String) -> NSRunningApplication? {
  NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == bundleId }
}
