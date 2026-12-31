// UIKit's drawing. It writes down what to draw, and the page draws it when a 3D scene uses the image.
//
// One line per command, with fields that end with U+001F: `size` width height, `fill` color x y width height,
// `gradient` x1 y1 x2 y2 and then a place and a color for each stop, `text` color font x y text.

public final class CGImage: Sendable {
  public let drawing: String
  init(_ drawing: String) { self.drawing = drawing }
}
public final class UIImage: Sendable {
  public let cgImage: CGImage?
  init(_ image: CGImage) { cgImage = image }
}

public final class CGColor: Sendable {
  let css: String
  init(_ color: UIColor) { css = color.css }
}
/// The only arrays that drawing needs are arrays of colors.
public typealias CFArray = [CGColor]
public final class CGColorSpace: Sendable {}

public final class CGGradient: Sendable {
  let stops: [(color: CGColor, place: CGFloat)]
  public init?(colorsSpace: CGColorSpace?, colors: CFArray, locations: [CGFloat]) {
    guard colors.count == locations.count else { return nil }
    stops = Array(zip(colors, locations))
  }
}
public struct CGGradientDrawingOptions: OptionSet, Sendable {
  public let rawValue: Int
  public init(rawValue: Int) { self.rawValue = rawValue }
  public static let drawsBeforeStartLocation = CGGradientDrawingOptions(rawValue: 1)
  public static let drawsAfterEndLocation = CGGradientDrawingOptions(rawValue: 2)
}

// Safe: the browser gives Swift one thread.
nonisolated(unsafe) private var commands = ""
nonisolated(unsafe) private var fillColor = "#000"
private func write(_ parts: Any...) { commands += parts.map { "\($0)" }.joined(separator: "\u{1F}") + "\n" }

public final class CGContext {
  public func fill(_ rect: CGRect) { write("fill", fillColor, rect.minX, rect.minY, rect.width, rect.height) }
  public func drawLinearGradient(_ gradient: CGGradient, start: CGPoint, end: CGPoint, options: CGGradientDrawingOptions) {
    let stops = gradient.stops.map { "\($0.place)\u{1F}\($0.color.css)" }.joined(separator: "\u{1F}")
    write("gradient", start.x, start.y, end.x, end.y, stops)
  }
}

public final class UIGraphicsImageRendererContext {
  public let cgContext = CGContext()
  public func fill(_ rect: CGRect) { cgContext.fill(rect) }
}
public final class UIGraphicsImageRendererFormat {
  /// Pixels per point.
  public var scale: CGFloat = 1
  public init() {}
}

public final class UIGraphicsImageRenderer {
  private let size: CGSize
  public init(size: CGSize, format: UIGraphicsImageRendererFormat = .init()) { self.size = size }
  public func image(actions: (UIGraphicsImageRendererContext) -> Void) -> UIImage {
    commands = ""
    write("size", size.width, size.height)
    actions(UIGraphicsImageRendererContext())
    return UIImage(CGImage(commands))
  }
}

extension UIColor {
  public static var white: UIColor { UIColor(Color.white) }
  public static var black: UIColor { UIColor(Color.black) }
  public static var clear: UIColor { UIColor(Color.clear) }

  public convenience init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
    self.init(Color(red: red, green: green, blue: blue, opacity: alpha))
  }
  public var cgColor: CGColor { CGColor(self) }
  public func setFill() { fillColor = css }
  var css: String { color.css(in: EnvironmentValues()) }
}

extension UIFont {
  public static func systemFont(ofSize size: CGFloat, weight: Font.Weight = .regular) -> UIFont {
    UIFont(.system(size: size, weight: weight))
  }
}

public final class NSAttributedString {
  public enum Key: Hashable, Sendable { case font, foregroundColor }
  private let text: String
  private let font: Font
  private let color: UIColor

  public init(string: String, attributes: [Key: Any] = [:]) {
    text = string
    font = (attributes[.font] as? UIFont)?.font ?? .system(size: 12)
    color = attributes[.foregroundColor] as? UIColor ?? .black
  }
  public func size() -> CGSize {
    CGSize(width: Host.measure(text, css: font.css, maxWidth: .infinity).width, height: font.lineHeight)
  }
  public func draw(at point: CGPoint) { write("text", color.css, font.css, point.x, point.y, text) }
}

@MainActor
public final class UIApplication {
  public static let shared = UIApplication()
  /// The browser decides itself when the screen turns off.
  public var isIdleTimerDisabled = false
}
