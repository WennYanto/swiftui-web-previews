public struct Font: Hashable, Sendable {
  public enum Design: Sendable { case `default`, serif, rounded, monospaced }

  public struct Weight: Hashable, Sendable {
    let css: Int
    public static let ultraLight = Weight(css: 100)
    public static let thin = Weight(css: 200)
    public static let light = Weight(css: 300)
    public static let regular = Weight(css: 400)
    public static let medium = Weight(css: 500)
    public static let semibold = Weight(css: 600)
    public static let bold = Weight(css: 700)
    public static let heavy = Weight(css: 800)
    public static let black = Weight(css: 900)
  }

  /// The height of a line of San Francisco, as a share of the font size: its ascent plus its descent.
  private static let lineShare = 1.193359375

  var size: Double
  var weight = Weight.regular
  var design = Design.default
  var hasEqualDigits = false
  /// From one line to the next. Without it, lines are as close as the font allows.
  var leading: Double?

  public static func system(size: CGFloat, weight: Weight? = nil, design: Design? = nil) -> Font {
    Font(size: size, weight: weight ?? .regular, design: design ?? .default)
  }
  public func weight(_ weight: Weight) -> Font {
    var copy = self
    copy.weight = weight
    return copy
  }
  public func bold() -> Font { weight(.bold) }

  // Sizes and leading for the standard text size, from Apple's Human Interface Guidelines.
  public static let largeTitle = Font(size: 34, leading: 41)
  public static let title = Font(size: 28, leading: 34)
  public static let title2 = Font(size: 22, leading: 28)
  public static let title3 = Font(size: 20, leading: 25)
  public static let headline = Font(size: 17, weight: .semibold, leading: 22)
  public static let body = Font(size: 17, leading: 22)
  public static let callout = Font(size: 16, leading: 21)
  public static let subheadline = Font(size: 15, leading: 20)
  public static let footnote = Font(size: 13, leading: 18)
  public static let caption = Font(size: 12, leading: 16)
  public static let caption2 = Font(size: 11, leading: 13)

  /// iOS rounds the height of a line up to a whole pixel, and an iPhone has three per point.
  var lineHeight: Double { (size * Self.lineShare * 3).rounded(.up) / 3 }

  func height(lines: Int) -> Double { lineHeight + Double(lines - 1) * (leading ?? lineHeight) }

  var css: String {
    let family = switch design {
    case .default: "-apple-system,system-ui,sans-serif"
    case .monospaced: "ui-monospace,monospace"
    case .rounded: "ui-rounded,-apple-system,system-ui,sans-serif"
    case .serif: "ui-serif,serif"
    }
    return "font:\(weight.css) \(size)px/\(leading ?? lineHeight)px \(family)" + (hasEqualDigits ? ";font-variant-numeric:tabular-nums" : "")
  }
}

public enum TextAlignment: Sendable { case leading, center, trailing }

/// A key in the app's translations. When there is none, the key itself is shown.
public struct LocalizedStringKey: Equatable, ExpressibleByStringInterpolation, Sendable {
  let key: String
  public init(_ value: String) { key = value }
  public init(stringLiteral value: String) { key = value }

  var text: String { Host.translation(of: key) ?? key }
}

public struct Text: View, Primitive, Equatable, Sendable {
  private let text: String
  private var ownFont: Font?
  private var ownWeight: Font.Weight?
  private var ownColor: Color?

  public init(_ key: LocalizedStringKey) { text = key.text }
  public init(verbatim text: String) { self.text = text }
  @_disfavoredOverload
  public init<S: StringProtocol>(_ text: S) { self.text = String(text) }

  public func font(_ font: Font?) -> Text { with { $0.ownFont = font } }
  public func fontWeight(_ weight: Font.Weight?) -> Text { with { $0.ownWeight = weight } }
  public func bold() -> Text { fontWeight(.bold) }
  public func foregroundColor(_ color: Color?) -> Text { with { $0.ownColor = color } }

  private func with(_ change: (inout Text) -> Void) -> Text {
    var copy = self
    change(&copy)
    return copy
  }

  func makeNodes(_ context: Context) -> [Node] {
    let environment = context.environment
    var font = ownFont ?? environment.font ?? .body
    if let weight = ownWeight ?? environment.fontWeight { font.weight = weight }
    if font.design == .default, let design = environment.fontDesign { font.design = design }
    font.hasEqualDigits = environment.hasEqualDigits
    let color = ownColor ?? environment.foreground ?? .primary
    return [TextNode(context.path, text, font, color: color.css(in: environment), limit: environment.lineLimit,
                     alignment: environment.multilineTextAlignment, leastScale: environment.minimumScaleFactor)]
  }
}

final class TextNode: Node {
  /// Measurements stay valid for as long as the page is open.
  private static var known: [String: (width: Double, lines: Int)] = [:]

  private let text: String
  private let font: Font
  private let color: String
  private let limit: Int?
  private let alignment: TextAlignment
  /// The text may shrink to this share of its size to fit on its lines.
  private let leastScale: Double

  init(_ id: String, _ text: String, _ font: Font, color: String, limit: Int? = nil, alignment: TextAlignment = .leading, leastScale: Double = 1) {
    self.leastScale = leastScale
    (self.text, self.font, self.color, self.limit, self.alignment) = (text, font, color, limit, alignment)
    super.init(id)
  }

  override var spokenText: String { text }

  private func fittingFont(_ proposal: Proposal) -> Font {
    guard leastScale < 1, limit == 1, let room = proposal.width else { return font }
    let width = measure(font, .infinity).width
    guard width > room, room > 0 else { return font }
    var smaller = font
    smaller.size *= max(leastScale, room / width * 0.995)
    return smaller
  }

  private func measure(_ font: Font, _ maxWidth: Double) -> (width: Double, lines: Int) {
    let key = "\(font.css)|\(maxWidth)|\(text)"
    let result = Self.known[key] ?? Host.measure(text, css: font.css, maxWidth: maxWidth)
    Self.known[key] = result
    return result
  }

  override func measure(_ proposal: Proposal) -> CGSize {
    let maxWidth = limit == 1 ? .infinity : proposal.width ?? .infinity
    let font = fittingFont(proposal)
    let result = measure(font, maxWidth)
    // Rounded up to a pixel, like the height of a line.
    let width = min((result.width * 3).rounded(.up) / 3, proposal.width.map { max($0, 0) } ?? .infinity)
    return CGSize(width: width, height: font.height(lines: min(result.lines, limit ?? .max)))
  }

  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: DrawingBoard) {
    var css = "\(fittingFont(proposal).css);color:\(color)"
    switch alignment {
    case .leading: break
    case .center: css += ";text-align:center"
    case .trailing: css += ";text-align:right"
    }
    if let limit { css += ";overflow:hidden;display:-webkit-box;-webkit-box-orient:vertical;-webkit-line-clamp:\(limit)" }
    canvas.add(.text, id, CGRect(origin: origin, size: size(proposal)), css: css, text: text)
  }
}
