/// An outline. It is kept as SVG path data, which the page draws as it is.
public struct Path: Equatable, Sendable {
  var svg = ""

  public init() {}
  public init(_ build: (inout Path) -> Void) { build(&self) }
  init(svg: String) { self.svg = svg }

  public mutating func move(to point: CGPoint) { svg += "M\(point.x) \(point.y)" }
  public mutating func addLine(to point: CGPoint) { svg += "L\(point.x) \(point.y)" }
  public mutating func addQuadCurve(to point: CGPoint, control: CGPoint) {
    svg += "Q\(control.x) \(control.y) \(point.x) \(point.y)"
  }
  public mutating func addCurve(to point: CGPoint, control1: CGPoint, control2: CGPoint) {
    svg += "C\(control1.x) \(control1.y) \(control2.x) \(control2.y) \(point.x) \(point.y)"
  }
  public mutating func closeSubpath() { svg += "Z" }

  public mutating func addRect(_ rect: CGRect) {
    svg += "M\(rect.minX) \(rect.minY)H\(rect.maxX)V\(rect.maxY)H\(rect.minX)Z"
  }
  public init(roundedRect rect: CGRect, cornerRadius: CGFloat) { addCorners(rect, cornerRadius, cornerRadius) }
  public init(ellipseIn rect: CGRect) { addEllipse(in: rect) }
  public mutating func addLines(_ points: [CGPoint]) {
    for (index, point) in points.enumerated() { index == 0 ? move(to: point) : addLine(to: point) }
  }

  public mutating func addEllipse(in rect: CGRect) {
    addCorners(rect, rect.width / 2, rect.height / 2)
  }
  mutating func addCorners(_ rect: CGRect, _ x: Double, _ y: Double) {
    let arc = "A\(x) \(y) 0 0 1"
    svg += "M\(rect.minX + x) \(rect.minY)H\(rect.maxX - x)\(arc) \(rect.maxX) \(rect.minY + y)"
      + "V\(rect.maxY - y)\(arc) \(rect.maxX - x) \(rect.maxY)"
      + "H\(rect.minX + x)\(arc) \(rect.minX) \(rect.maxY - y)"
      + "V\(rect.minY + y)\(arc) \(rect.minX + x) \(rect.minY)Z"
  }
}

public protocol Shape: View, Sendable {
  nonisolated func path(in rect: CGRect) -> Path
}

public protocol InsettableShape: Shape {
  associatedtype InsetShape: InsettableShape
  nonisolated func inset(by amount: CGFloat) -> InsetShape
}

extension Shape {
  /// A shape without a style takes the foreground color.
  public var body: some View { _ShapeView(shape: self, style: nil as Color?) }

  public func fill<S: ShapeStyle>(_ style: S) -> _ShapeView<Self, S> { _ShapeView(shape: self, style: style) }
  public func stroke<S: ShapeStyle>(_ style: S, lineWidth: CGFloat = 1) -> some View {
    _ShapeView(shape: self, style: style, lineWidth: lineWidth)
  }
}

extension Shape where Self == RoundedRectangle {
  public static func rect(cornerRadius: CGFloat) -> Self { RoundedRectangle(cornerRadius: cornerRadius) }
}
extension Shape where Self == Rectangle { public static var rect: Self { Rectangle() } }
extension Shape where Self == Capsule { public static var capsule: Self { Capsule() } }
extension Shape where Self == Circle { public static var circle: Self { Circle() } }

extension _ShapeView where S: InsettableShape {
  /// A border on top of the filled shape.
  public func strokeBorder<T: ShapeStyle>(_ style: T, lineWidth: CGFloat = 1) -> some View {
    overlay { shape.strokeBorder(style, lineWidth: lineWidth) }
  }
}

extension InsettableShape {
  /// Draws a border that stays inside the shape.
  public func strokeBorder<S: ShapeStyle>(_ style: S, lineWidth: CGFloat = 1) -> some View {
    _ShapeView(shape: inset(by: lineWidth / 2), style: style, lineWidth: lineWidth)
  }
}

public struct Rectangle: InsettableShape {
  private var amount = 0.0
  public init() {}
  public nonisolated func path(in rect: CGRect) -> Path { Path { $0.addRect(rect.insetBy(dx: amount, dy: amount)) } }
  public nonisolated func inset(by amount: CGFloat) -> Rectangle {
    var copy = self
    copy.amount += amount
    return copy
  }
}

public struct RoundedRectangle: InsettableShape {
  private let cornerRadius: Double
  private var amount = 0.0
  public nonisolated init(cornerRadius: CGFloat) { self.cornerRadius = cornerRadius }

  public nonisolated func path(in rect: CGRect) -> Path {
    let rect = rect.insetBy(dx: amount, dy: amount)
    let radius = max(0, min(cornerRadius - amount, rect.width / 2, rect.height / 2))
    return Path { $0.addCorners(rect, radius, radius) }
  }
  public nonisolated func inset(by amount: CGFloat) -> RoundedRectangle {
    var copy = self
    copy.amount += amount
    return copy
  }
}

public struct Capsule: InsettableShape {
  private var amount = 0.0
  public init() {}
  public nonisolated func path(in rect: CGRect) -> Path {
    RoundedRectangle(cornerRadius: .infinity).inset(by: amount).path(in: rect)
  }
  public nonisolated func inset(by amount: CGFloat) -> Capsule {
    var copy = self
    copy.amount += amount
    return copy
  }
}

public struct Circle: InsettableShape {
  private var amount = 0.0
  public init() {}
  public nonisolated func path(in rect: CGRect) -> Path {
    let side = min(rect.width, rect.height)
    let square = CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side)
    return Path { $0.addEllipse(in: square.insetBy(dx: amount, dy: amount)) }
  }
  public nonisolated func inset(by amount: CGFloat) -> Circle {
    var copy = self
    copy.amount += amount
    return copy
  }
}

public struct _ShapeView<S: Shape, Style: ShapeStyle>: View, Primitive {
  let shape: S
  let style: Style?
  var lineWidth: Double?

  func makeNodes(_ context: Context) -> [Node] {
    let color = style?._color(in: context.environment) ?? context.environment.foreground ?? .primary
    let css = color.css(in: context.environment)
    return [ShapeNode(context.path, shape, css: lineWidth.map { "fill:none;stroke:\(css);stroke-width:\($0)" } ?? "fill:\(css)")]
  }
}

final class ShapeNode: Node {
  private let shape: any Shape
  private let css: String

  init(_ id: String, _ shape: any Shape, css: String) {
    (self.shape, self.css) = (shape, css)
    super.init(id)
  }

  override func measure(_ proposal: Proposal) -> CGSize {
    guard shape is Circle else { return CGSize(width: proposal.width ?? 10, height: proposal.height ?? 10) }
    // Offered only a width or only a height, a circle uses it for both.
    let side = min(proposal.width ?? proposal.height ?? 10, proposal.height ?? proposal.width ?? 10)
    return CGSize(width: side, height: side)
  }
  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: DrawingBoard) {
    let size = size(proposal)
    canvas.add(.path, id, CGRect(origin: origin, size: size), css: css, text: shape.path(in: CGRect(origin: .zero, size: size)).svg)
  }
}
