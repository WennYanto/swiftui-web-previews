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
    return [SymbolNode(context.path, name, color: color, ideal: size, isResizable: isResizable)]
  }
}

/// Our own drawings for symbol names. Apple's may not be shipped outside its platforms.
enum Symbols {
  /// SVG paths in a square of 24 by 24. Those in `lines` are drawn with a pen instead of filled.
  static func path(_ name: String) -> String {
    if let path = paths[name] ?? lines[name] { return path }
    if unknown.insert(name).inserted { Host.log("There is no drawing for the symbol \"\(name)\" yet.") }
    return missing
  }

  nonisolated(unsafe) private static var unknown: Set<String> = []      // safe: the browser gives Swift one thread

  /// How wide a symbol is, as a share of its height. The others are about square.
  static let widths = ["chevron.left": 0.65, "chevron.right": 0.65, "star": 1.1, "star.fill": 1.1]

  static func css(_ name: String, color: String) -> String {
    lines[name] == nil
      ? "fill:\(color);fill-rule:evenodd"
      : "fill:none;stroke:\(color);stroke-width:1.7;stroke-linecap:round;stroke-linejoin:round"
  }

  private static let bubble = "M4 4.5H20A1.5 1.5 0 0 1 21.5 6V15A1.5 1.5 0 0 1 20 16.5H11L6.5 20.5V16.5H4A1.5 1.5 0 0 1 2.5 15V6A1.5 1.5 0 0 1 4 4.5Z"
  private static let twoBubbles = "M3 3.5H14A1.5 1.5 0 0 1 15.5 5V10.5A1.5 1.5 0 0 1 14 12H8L5 14.8V12H3A1.5 1.5 0 0 1 1.5 10.5V5A1.5 1.5 0 0 1 3 3.5Z"
    + "M18.5 8.5H21A1.5 1.5 0 0 1 22.5 10V15.5A1.5 1.5 0 0 1 21 17H19.5V20L16.2 17H11A1.5 1.5 0 0 1 9.5 15.5V15"

  private static let lines = [
    "arrow.up": "M12 21.5V3M4.5 10.5L12 3L19.5 10.5",
    "arrow.turn.up.left": "M20 21V11A2.5 2.5 0 0 0 17.5 8.5H3.5M9.5 2.5L3.5 8.5L9.5 14.5",
    "arrow.turn.up.right": "M4 21V11A2.5 2.5 0 0 1 6.5 8.5H20.5M14.5 2.5L20.5 8.5L14.5 14.5",
    "chevron.left": "M15.5 4.5L8 12L15.5 19.5",
    "chevron.right": "M8.5 4.5L16 12L8.5 19.5",
    "figure.walk": "M12.5 7.8L11 14L14.5 17L15.5 22M11 14L10 18L7 22M12.5 7.8L8.8 10L8 13.5M12.5 7.8L14.5 11L17.5 12.2M13.2 3.2V3.3",
    "figure.wave": "M12 8.5V15L9.5 22M12 15L14.5 22M12 8.5L7.5 12.5M12 8.5L16.5 7L18 3M12 4V4.1M20.5 2.5Q21.5 4 21 5.8",
    "star": star,
    "arrow.right": "M2.5 12H21.5M14.5 5L21.5 12L14.5 19",
    "arrow.left": "M21.5 12H2.5M9.5 5L2.5 12L9.5 19",
    "arrow.2.squarepath": "M5 16.5V8A2 2 0 0 1 7 6H14.5M2 13.8L5 17L8 13.8M19 7.5V16A2 2 0 0 1 17 18H9.5M16 10.2L19 7L22 10.2",
    "bubble.left.and.bubble.right": twoBubbles,
    "bubble.left.and.text.bubble.right": twoBubbles + "M12.5 14.3H19M5 6.7H12M5 9H10",
    "quote.bubble": bubble + "M10.5 8.5Q8.5 9 8.5 11V12.2H10.5V10.5H8.7M15.5 8.5Q13.5 9 13.5 11V12.2H15.5V10.5H13.7",
    "photo.on.rectangle.angled": "M7.5 8H20.5A1.5 1.5 0 0 1 22 9.5V18.5A1.5 1.5 0 0 1 20.5 20H7.5A1.5 1.5 0 0 1 6 18.5V9.5A1.5 1.5 0 0 1 7.5 8ZM6.5 18L11 13.5L14 16.5L17 14L21.5 18M3.5 15.5L2 6.5A1.5 1.5 0 0 1 3.3 4.8L15.5 3.5A1.5 1.5 0 0 1 17 5M17.5 11.2H17.6",
    "poweroutlet.type.b": "M6 3H18A3 3 0 0 1 21 6V18A3 3 0 0 1 18 21H6A3 3 0 0 1 3 18V6A3 3 0 0 1 6 3ZM8.5 7.5V11M15.5 7.5V11M10.3 17.3V15.8A1.7 1.7 0 0 1 13.7 15.8V17.3Z",
    "paintpalette": "M12 3C6.5 3 2 6.8 2 12S6.5 21 11.5 21C13.5 21 14 19.5 13.3 18.2C12.5 16.7 13.5 15.3 15.2 15.3H18.5C20.7 15.3 22 13.8 22 11.5C22 6.5 17.5 3 12 3ZM6.5 12.5H6.6M8.5 8H8.6M13.5 6.7H13.6M18 9.5H18.1",
    "waveform.path": "M1.5 12H5L7 7.5L10 18L13 4L16 16L18 12H22.5",
    "rectangle.stack": "M4.5 9H19.5A1.5 1.5 0 0 1 21 10.5V19A1.5 1.5 0 0 1 19.5 20.5H4.5A1.5 1.5 0 0 1 3 19V10.5A1.5 1.5 0 0 1 4.5 9ZM5 6.2H19M7 3.5H17",
    "hand.draw": "M9 21C6.5 19 4.5 16.5 3.8 14.8C3.2 13.3 5 12.5 6 13.6L8 15.8V6.5A1.5 1.5 0 0 1 11 6.5V12L17 13.2A2.5 2.5 0 0 1 19 15.7L18.2 21ZM14 4.5C17 3 21 4.5 21.5 8",
    "gear": "M12 5A7 7 0 1 0 12 19A7 7 0 1 0 12 5ZM12 9.5A2.5 2.5 0 1 0 12 14.5A2.5 2.5 0 1 0 12 9.5ZM12 2V5M12 19V22M2 12H5M19 12H22M4.9 4.9L7 7M17 17L19.1 19.1M4.9 19.1L7 17M17 7L19.1 4.9",
  ]

  private static let missing = "M3 3H21V21H3ZM5 5V19H19V5Z"
  private static let star = "M12 2.4L14.9 8.9L22 9.6L16.7 14.4L18.2 21.4L12 17.8L5.8 21.4L7.3 14.4L2 9.6L9.1 8.9Z"
  private static let paths = [
    "location.north.fill": "M12 1.5L20.5 21.5Q20.7 22.6 19.6 22.2L12 18.6L4.4 22.2Q3.3 22.6 3.5 21.5Z",
    "pause.fill": "M6 4H9.2A.8 .8 0 0 1 10 4.8V19.2A.8 .8 0 0 1 9.2 20H6A.8 .8 0 0 1 5.2 19.2V4.8A.8 .8 0 0 1 6 4Z"
      + "M14.8 4H18A.8 .8 0 0 1 18.8 4.8V19.2A.8 .8 0 0 1 18 20H14.8A.8 .8 0 0 1 14 19.2V4.8A.8 .8 0 0 1 14.8 4Z",
    "video.fill": "M3.5 5.5H14A2.5 2.5 0 0 1 16.5 8V16A2.5 2.5 0 0 1 14 18.5H3.5A2.5 2.5 0 0 1 1 16V8A2.5 2.5 0 0 1 3.5 5.5Z"
      + "M17.8 10L21.8 6.8Q23.2 6 23.2 7.5V16.5Q23.2 18 21.8 17.2L17.8 14Z",
    "star.fill": star,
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

  init(_ id: String, _ name: String, color: String, ideal: Double, isResizable: Bool) {
    (self.name, self.css, self.ideal, self.isResizable) = (name, Symbols.css(name, color: color), ideal, isResizable)
    super.init(id)
  }

  override func measure(_ proposal: Proposal) -> CGSize {
    guard isResizable else { return CGSize(width: ideal * (Symbols.widths[name] ?? 1), height: ideal) }
    return CGSize(width: proposal.width ?? ideal, height: proposal.height ?? ideal)
  }
  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: DrawingBoard) {
    var frame = CGRect(origin: origin, size: size(proposal))
    if !isResizable {
      frame.origin.x += (frame.width - ideal) / 2
      frame.size.width = ideal
    }
    canvas.add(.path, id, frame, css: css, text: Symbols.path(name),
               attributes: "viewBox=0 0 24 24")
  }
}
