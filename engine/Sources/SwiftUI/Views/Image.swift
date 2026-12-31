public struct Image: View, Primitive, Sendable {
  private let name: String
  private var isResizable = false

  public init(systemName: String) { name = systemName }
  public func resizable() -> Image {
    var copy = self
    copy.isResizable = true
    return copy
  }

  func makeNodes(_ context: Context) -> [Node] {
    let color = (context.environment.foreground ?? .primary).css(in: context.environment)
    let size = (context.environment.font ?? .body).size * 1.18      // a symbol is a little taller than its text
    return [SymbolNode(context.path, name, css: "fill:\(color);fill-rule:evenodd", ideal: size, isResizable: isResizable)]
  }
}

/// Our own drawings for symbol names. Apple's may not be shipped outside its platforms.
enum Symbols {
  /// SVG paths in a square of 24 by 24.
  static func path(_ name: String) -> String {
    if let path = paths[name] { return path }
    Host.log("There is no drawing for the symbol \"\(name)\" yet.")
    return missing
  }

  private static let missing = "M3 3H21V21H3ZM5 5V19H19V5Z"
  private static let paths = [
    "checkmark": "M3.2 13L5.2 11.2L9.6 16L18.8 4.4L21 6.1L9.7 20.2Z",
    "checkmark.seal.fill": seal + "M7.2 12.7L8.6 11.5L10.9 14.3L15.4 7.3L16.9 8.3L11.1 17.4Z",
  ]

  /// A round badge with eight soft points.
  private static let seal: String = {
    // Sines and cosines of 0, 22.5, 45, … degrees, so the engine needs no math library.
    let quarter = [(1.0, 0.0), (0.92388, 0.38268), (0.70711, 0.70711), (0.38268, 0.92388)]
    let turns = quarter + quarter.map { (-$0.1, $0.0) } + quarter.map { (-$0.0, -$0.1) } + quarter.map { ($0.1, -$0.0) }
    func point(_ index: Int, _ radius: Double) -> String {
      "\(12 + turns[index % 16].0 * radius) \(12 + turns[index % 16].1 * radius)"
    }
    // Curves run from valley to valley, and each point pulls the line outward.
    return "M" + point(1, 10.4) + (1...8).map { "Q\(point($0 * 2, 13.4)) \(point($0 * 2 + 1, 10.4))" }.joined() + "Z"
  }()
}

final class SymbolNode: Node {
  private let name: String
  private let css: String
  private let ideal: Double
  private let isResizable: Bool

  init(_ id: String, _ name: String, css: String, ideal: Double, isResizable: Bool) {
    (self.name, self.css, self.ideal, self.isResizable) = (name, css, ideal, isResizable)
    super.init(id)
  }

  override func measure(_ proposal: Proposal) -> CGSize {
    guard isResizable else { return CGSize(width: ideal, height: ideal) }
    return CGSize(width: proposal.width ?? ideal, height: proposal.height ?? ideal)
  }
  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: Canvas) {
    canvas.add(.path, id, CGRect(origin: origin, size: size(proposal)), css: css, text: Symbols.path(name),
               attributes: "viewBox=0 0 24 24")
  }
}
