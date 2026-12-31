/// Something that can fill a shape or color a text. For now, every style is a color.
public protocol ShapeStyle: Sendable {
  func _color(in environment: EnvironmentValues) -> Color
}

public struct Color: Hashable, Sendable {
  public enum RGBColorSpace: Sendable { case sRGB, sRGBLinear, displayP3 }

  public struct Resolved: Hashable, Sendable {
    public var red, green, blue, opacity: Float
  }

  private var light, dark: Resolved

  private init(light: Resolved, dark: Resolved) { (self.light, self.dark) = (light, dark) }

  public init(_ space: RGBColorSpace = .sRGB, red: Double, green: Double, blue: Double, opacity: Double = 1) {
    let color = Resolved(red: Float(red), green: Float(green), blue: Float(blue), opacity: Float(opacity))
    self.init(light: color, dark: color)
  }
  public init(_ space: RGBColorSpace = .sRGB, white: Double, opacity: Double = 1) {
    self.init(space, red: white, green: white, blue: white, opacity: opacity)
  }
  public init(_ color: UIColor) { self = color.color }
  public init(uiColor: UIColor) { self = color(of: uiColor) }

  /// A system color, which differs in light and dark mode.
  private init(_ light: UInt32, _ dark: UInt32, opacity: Float = 1) {
    func resolve(_ hex: UInt32) -> Resolved {
      Resolved(red: Float(hex >> 16 & 0xFF) / 255, green: Float(hex >> 8 & 0xFF) / 255, blue: Float(hex & 0xFF) / 255,
               opacity: opacity)
    }
    self.init(light: resolve(light), dark: resolve(dark))
  }

  public func resolve(in environment: EnvironmentValues) -> Resolved {
    environment.colorScheme == .dark ? dark : light
  }
  public func opacity(_ opacity: Double) -> Color {
    var copy = self
    copy.light.opacity *= Float(opacity)
    copy.dark.opacity *= Float(opacity)
    return copy
  }

  func css(in environment: EnvironmentValues) -> String {
    let color = resolve(in: environment)
    func part(_ value: Float) -> Int { Int((min(1, max(0, value)) * 255).rounded()) }
    return "rgba(\(part(color.red)),\(part(color.green)),\(part(color.blue)),\(color.opacity))"
  }

  static let tertiary = Color(0x3C3C43, 0xEBEBF5, opacity: 0.3)
  static let separator = Color(0x3C3C43, 0x545458, opacity: 0.12)
  static let background = Color(0xFFFFFF, 0x000000)
  static let groupedBackground = Color(0xF2F2F7, 0x000000)
  static let groupedRow = Color(0xFFFFFF, 0x1C1C1E)
  static let control = Color(0xFFFFFF, 0x48484C, opacity: 0.6)
  static let menu = Color(0xF9F9FB, 0x252527)

  public static let clear = Color(white: 0, opacity: 0)
  public static let black = Color(white: 0)
  public static let white = Color(white: 1)
  public static let primary = Color(0x000000, 0xFFFFFF)
  public static let secondary = Color(0x3C3C43, 0xEBEBF5, opacity: 0.6)
  public static let accentColor = blue
  public static let red = Color(0xFF383C, 0xFF4245)
  public static let orange = Color(0xFF8D28, 0xFF9230)
  public static let yellow = Color(0xFFCC00, 0xFFD600)
  public static let green = Color(0x34C759, 0x30D158)
  public static let mint = Color(0x00C8B3, 0x00DAC3)
  public static let teal = Color(0x00C3D0, 0x00D2E0)
  public static let cyan = Color(0x00C0E8, 0x3CD3FE)
  public static let blue = Color(0x0088FF, 0x0091FF)
  public static let indigo = Color(0x6155F5, 0x6D7CFF)
  public static let purple = Color(0xCB30E0, 0xDB34F2)
  public static let pink = Color(0xFF2D55, 0xFF375F)
  public static let brown = Color(0xAC7F5E, 0xB78A66)
  public static let gray = Color(0x8E8E93, 0x8E8E93)
}

private func color(of uiColor: UIColor) -> Color { uiColor.color }

extension Color: ShapeStyle {
  public func _color(in environment: EnvironmentValues) -> Color { self }
}

extension ShapeStyle where Self == Color {
  public static var clear: Color { .clear }
  public static var black: Color { .black }
  public static var white: Color { .white }
  public static var primary: Color { .primary }
  public static var secondary: Color { .secondary }
  public static var red: Color { .red }
  public static var orange: Color { .orange }
  public static var yellow: Color { .yellow }
  public static var green: Color { .green }
  public static var blue: Color { .blue }
  public static var purple: Color { .purple }
  public static var pink: Color { .pink }
  public static var gray: Color { .gray }
}

/// A color is also a view, which fills the space it gets.
extension Color: View, Primitive {
  func makeNodes(_ context: Context) -> [Node] { [FillNode(context.path, css(in: context.environment))] }
}

final class FillNode: Node {
  private let css: String
  init(_ id: String, _ css: String) {
    self.css = css
    super.init(id)
  }
  override func measure(_ proposal: Proposal) -> CGSize {
    CGSize(width: proposal.width ?? 10, height: proposal.height ?? 10)
  }
  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: DrawingBoard) {
    canvas.add(.box, id, canvas.extend(CGRect(origin: origin, size: size(proposal))), css: "background:\(css)")
  }
}

public struct LinearGradient: View, Primitive {
  private let colors: [Color]
  private let start, end: UnitPoint
  public init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) { (self.colors, start, end) = (colors, startPoint, endPoint) }
  func makeNodes(_ context: Context) -> [Node] {
    let colors = colors.map { $0.css(in: context.environment) }.joined(separator: ",")
    // Corner to corner in a box that isn't square, CSS and SwiftUI differ a little.
    let angle = atan2(end.x - start.x, start.y - end.y)
    return [FillNode(context.path, "linear-gradient(\(angle)rad,\(colors))")]
  }
}
