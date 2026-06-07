import Cocoa

/// What Cmd+W does while this app is frontmost.
enum CloseBehavior: String {
  /// Let the app handle Cmd+W natively (close the focused window).
  case close
  /// Close the focused window when several are open, but hide the app instead
  /// of closing its last window.
  case hide
}

struct TargetApp: Decodable {
  let path: String
  /// Single key bound to Cmd+Opt+<openKey> to activate/launch this app.
  let openKey: String
  /// How Cmd+W behaves for this app. Defaults to `.close`.
  let closeBehavior: CloseBehavior
  /// Initial auto-hide state: when true, the app starts out hiding on
  /// deactivation. Can be toggled at runtime with Cmd+'. Defaults to false.
  let autoHide: Bool

  private enum CodingKeys: String, CodingKey {
    case path, openKey, closeBehavior, autoHide
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    path = try container.decode(String.self, forKey: .path)
    openKey = try container.decode(String.self, forKey: .openKey)
    let rawCloseBehavior = try container.decodeIfPresent(String.self, forKey: .closeBehavior)
    // Unknown / missing values fall back to `.close` rather than failing the
    // whole config load.
    closeBehavior = rawCloseBehavior.flatMap(CloseBehavior.init(rawValue:)) ?? .close
    autoHide = try container.decodeIfPresent(Bool.self, forKey: .autoHide) ?? false
  }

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
