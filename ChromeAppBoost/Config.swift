import Cocoa

let targetAppPath = "~/Applications/Chrome Apps.localized/Slack.app"
let targetAppURL = URL(fileURLWithPath: (targetAppPath as NSString).expandingTildeInPath)

/// The display name used by the Dock for the target app. Falls back through
/// localized → unlocalized Info.plist keys → the .app file name.
func dockTitleForTarget() -> String {
  let bundle = Bundle(url: targetAppURL)
  if let name = bundle?.localizedInfoDictionary?["CFBundleDisplayName"] as? String, !name.isEmpty {
    return name
  }
  if let name = bundle?.infoDictionary?["CFBundleDisplayName"] as? String, !name.isEmpty {
    return name
  }
  if let name = bundle?.infoDictionary?["CFBundleName"] as? String, !name.isEmpty {
    return name
  }
  return (targetAppURL.lastPathComponent as NSString).deletingPathExtension
}
