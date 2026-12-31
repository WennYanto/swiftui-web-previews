/// A view that draws lines and areas.
public struct Canvas: View, Primitive {
  private let draw: (inout GraphicsContext, CGSize) -> Void
  public init(renderer: @escaping (inout GraphicsContext, CGSize) -> Void) { draw = renderer }
  func makeNodes(_ context: Context) -> [Node] { [CanvasNode(context.path, context.environment, draw)] }
}

public struct GraphicsContext {
  public struct Shading: Sendable {
    let color: Color
    public static func color(_ color: Color) -> Shading { Shading(color: color) }
  }
  let environment: EnvironmentValues
  fileprivate(set) var drawings: [(path: Path, css: String)] = []

  public mutating func fill(_ path: Path, with shading: Shading) {
    drawings.append((path, "fill:\(shading.color.css(in: environment))"))
  }
  public mutating func stroke(_ path: Path, with shading: Shading, style: StrokeStyle) {
    drawings.append((path, "fill:none;stroke:\(shading.color.css(in: environment));\(style.css)"))
  }
  public mutating func stroke(_ path: Path, with shading: Shading, lineWidth: CGFloat = 1) {
    stroke(path, with: shading, style: StrokeStyle(lineWidth: lineWidth))
  }
}

public struct StrokeStyle: Equatable, Sendable {
  public enum Cap: String, Sendable { case butt, round, square }
  public enum Join: String, Sendable { case miter, round, bevel }
  let lineWidth: Double
  let cap: Cap
  let join: Join
  public init(lineWidth: CGFloat = 1, lineCap: Cap = .butt, lineJoin: Join = .miter) {
    (self.lineWidth, cap, join) = (lineWidth, lineCap, lineJoin)
  }
  var css: String { "stroke-width:\(lineWidth);stroke-linecap:\(cap.rawValue);stroke-linejoin:\(join.rawValue)" }
}

private final class CanvasNode: Node {
  private let environment: EnvironmentValues
  private let draw: (inout GraphicsContext, CGSize) -> Void

  init(_ id: String, _ environment: EnvironmentValues, _ draw: @escaping (inout GraphicsContext, CGSize) -> Void) {
    (self.environment, self.draw) = (environment, draw)
    super.init(id)
  }
  override func measure(_ proposal: Proposal) -> CGSize { CGSize(width: proposal.width ?? 10, height: proposal.height ?? 10) }
  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: DrawingBoard) {
    let frame = CGRect(origin: origin, size: size(proposal))
    var context = GraphicsContext(environment: environment)
    draw(&context, frame.size)
    canvas.add(.box, id, frame, css: "overflow:hidden", content: {
      for (index, drawing) in context.drawings.enumerated() {
        canvas.add(.path, "\(id)/\(index)", frame, css: drawing.css, text: drawing.path.svg)
      }
    })
  }
}

// MARK: - GeometryReader

public struct GeometryProxy {
  public let size: CGSize
}

/// Takes all the space it is offered, and tells its content how much that is.
public struct GeometryReader<Content: View>: View, Primitive {
  private let content: (GeometryProxy) -> Content
  public init(@ViewBuilder content: @escaping (GeometryProxy) -> Content) { self.content = content }

  func makeNodes(_ context: Context) -> [Node] {
    // The size is known only after the layout. When it differs from last time, the runtime starts over.
    let box = Runtime.shared.keepState(context.path + ".size") { CGSize.zero }
    let children = resolve(content(GeometryProxy(size: box.value)), context.inside("g"))
    return [GeometryNode(context.path, box, OverlapNode(context.path + "/all", alignment: .topLeading, children: children))]
  }
}

private final class GeometryNode: WrapperNode {
  private let known: StateBox<CGSize>
  init(_ id: String, _ known: StateBox<CGSize>, _ child: Node) {
    self.known = known
    super.init(id, child)
  }
  override func measure(_ proposal: Proposal) -> CGSize { CGSize(width: proposal.width ?? 10, height: proposal.height ?? 10) }
  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: DrawingBoard) {
    let own = size(proposal)
    if own != known.value {
      known.value = own
      Runtime.shared.setNeedsUpdate()
    }
    child.place(at: origin, Proposal(own), on: canvas)
  }
}

// MARK: - A view that the page draws

/// A box that something else fills, such as a 3D scene.
public struct _PageView: View, Primitive {
  private let attributes: String
  public init(attributes: String) { self.attributes = attributes }
  func makeNodes(_ context: Context) -> [Node] {
    [EffectNode(context.path, FillNode(context.path + "/fill", "transparent"), attributes: attributes)]
  }
}
