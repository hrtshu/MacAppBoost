import Cocoa

final class PinOverlayWindow: NSPanel {
  /// Wraps an already-sized inner view in a borderless overlay panel, adding
  /// the requested padding and optional dark rounded background.
  private init(
    innerView: NSView,
    paddingX: CGFloat,
    paddingY: CGFloat,
    withBackground: Bool,
    level: NSWindow.Level
  ) {
    let width = innerView.frame.width + paddingX * 2
    let height = innerView.frame.height + paddingY * 2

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

    innerView.frame.origin = NSPoint(x: paddingX, y: paddingY)
    container.addSubview(innerView)

    self.contentView = container
  }

  /// A text (or emoji) badge.
  convenience init(
    text: String,
    fontSize: CGFloat = 11,
    withBackground: Bool = true,
    paddingX: CGFloat? = nil,
    paddingY: CGFloat? = nil,
    level: NSWindow.Level = .floating
  ) {
    let label = Self.makeLabel(text, fontSize: fontSize)
    self.init(
      innerView: label,
      paddingX: paddingX ?? (withBackground ? 10 : 0),
      paddingY: paddingY ?? (withBackground ? 5 : 0),
      withBackground: withBackground,
      level: level
    )
  }

  /// An SF Symbol badge, optionally followed by a text label.
  convenience init(
    symbolName: String,
    text: String? = nil,
    pointSize: CGFloat = 12,
    withBackground: Bool = false,
    paddingX: CGFloat? = nil,
    paddingY: CGFloat? = nil,
    level: NSWindow.Level = .floating
  ) {
    let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
    let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
      .withSymbolConfiguration(config)
    let imageView = NSImageView()
    imageView.image = image
    imageView.contentTintColor = .white
    imageView.imageScaling = .scaleProportionallyUpOrDown
    imageView.frame = NSRect(origin: .zero, size: image?.size ?? .zero)

    let inner: NSView
    if let text = text {
      let label = Self.makeLabel(text, fontSize: pointSize)
      let spacing: CGFloat = 5
      let height = max(imageView.frame.height, label.frame.height)
      let width = imageView.frame.width + spacing + label.frame.width
      let stack = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
      imageView.frame.origin = NSPoint(x: 0, y: (height - imageView.frame.height) / 2)
      label.frame.origin = NSPoint(x: imageView.frame.width + spacing, y: (height - label.frame.height) / 2)
      stack.addSubview(imageView)
      stack.addSubview(label)
      inner = stack
    } else {
      inner = imageView
    }

    self.init(
      innerView: inner,
      paddingX: paddingX ?? (withBackground ? 10 : 0),
      paddingY: paddingY ?? (withBackground ? 5 : 0),
      withBackground: withBackground,
      level: level
    )
  }

  private static func makeLabel(_ text: String, fontSize: CGFloat) -> NSTextField {
    let label = NSTextField(labelWithString: text)
    label.font = .systemFont(ofSize: fontSize, weight: .semibold)
    label.textColor = .white
    label.alignment = .center
    label.sizeToFit()
    return label
  }
}
