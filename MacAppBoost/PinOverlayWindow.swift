import Cocoa

final class PinOverlayWindow: NSPanel {
  init(
    text: String,
    fontSize: CGFloat = 11,
    withBackground: Bool = true,
    paddingX: CGFloat? = nil,
    paddingY: CGFloat? = nil,
    level: NSWindow.Level = .floating
  ) {
    let label = NSTextField(labelWithString: text)
    label.font = .systemFont(ofSize: fontSize, weight: .semibold)
    label.textColor = .white
    label.alignment = .center
    label.sizeToFit()

    let resolvedPaddingX = paddingX ?? (withBackground ? 10 : 0)
    let resolvedPaddingY = paddingY ?? (withBackground ? 5 : 0)
    let width = label.frame.width + resolvedPaddingX * 2
    let height = label.frame.height + resolvedPaddingY * 2

    super.init(
      contentRect: NSRect(x: 0, y: 0, width: width, height: height),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    self.level = level
    self.isOpaque = false
    self.backgroundColor = .clear
    self.hasShadow = false
    self.ignoresMouseEvents = true
    self.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]

    let container = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
    if withBackground {
      container.wantsLayer = true
      container.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.7).cgColor
      container.layer?.cornerRadius = 6
    }

    label.frame = NSRect(x: resolvedPaddingX, y: resolvedPaddingY, width: label.frame.width, height: label.frame.height)
    container.addSubview(label)

    self.contentView = container
  }
}
