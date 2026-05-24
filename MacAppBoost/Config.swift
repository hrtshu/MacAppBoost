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

/// Maps a digit (0-9) used with Option+Command to the target app it activates.
let targetApps: [Int: TargetApp] = [
  1: TargetApp(path: "~/Applications/Chrome Apps.localized/Slack.app"),
  2: TargetApp(path: "~/Applications/Chrome Apps.localized/Google Calendar.app"),
  3: TargetApp(path: "~/Applications/Chrome Apps.localized/Notion.app"),
]

func runningApp(withBundleIdentifier bundleId: String) -> NSRunningApplication? {
  NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == bundleId }
}
