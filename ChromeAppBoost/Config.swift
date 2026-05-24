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

  /// The display name used by the Dock for this app. Falls back through
  /// localized → unlocalized Info.plist keys → the .app file name.
  var dockTitle: String {
    if let name = bundle?.localizedInfoDictionary?["CFBundleDisplayName"] as? String, !name.isEmpty {
      return name
    }
    if let name = bundle?.infoDictionary?["CFBundleDisplayName"] as? String, !name.isEmpty {
      return name
    }
    if let name = bundle?.infoDictionary?["CFBundleName"] as? String, !name.isEmpty {
      return name
    }
    return (url.lastPathComponent as NSString).deletingPathExtension
  }
}

/// Maps a digit (0-9) used with Option+Command to the target app it activates.
let targetApps: [Int: TargetApp] = [
  1: TargetApp(path: "~/Applications/Chrome Apps.localized/Slack.app"),
  2: TargetApp(path: "~/Applications/Chrome Apps.localized/Google Calendar.app"),
  3: TargetApp(path: "~/Applications/Chrome Apps.localized/Notion.app"),
]

func runningApp(withBundleIdentifier bundleId: String) -> NSRunningApplication? {
  NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == bundleId }
}
