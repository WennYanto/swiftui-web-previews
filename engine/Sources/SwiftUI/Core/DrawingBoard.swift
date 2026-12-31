/// Collects the boxes to show, back to front, and sends them to the page.
///
/// The page receives one record per box, with these fields: id, index of the parent box (-1 for none),
/// kind, x, y, width, height, CSS, content, number of the tap action (-1 for none), attributes.
/// Fields end with U+001F, records with U+001E, and attributes with U+001D.
@MainActor
final class DrawingBoard {
  enum Kind: String {
    case box, text, path, scroll
  }

  /// The whole screen, and the part that the status bar, the title bar and the home indicator leave free.
  let screen: CGRect
  var safeArea: CGRect
  let isDark: Bool

  /// Drawn last, over everything else: the open menu.
  var overlay: (() -> Void)?

  private(set) var actions: [@MainActor () -> Void] = []
  private var records = ""
  private var count = 0
  private var parent = -1
  private var parentOrigin = CGPoint.zero

  init(screen: CGRect, safeArea: CGRect, isDark: Bool) {
    (self.screen, self.safeArea, self.isDark) = (screen, safeArea, isDark)
  }

  /// Adds a box. Boxes that `content` adds go inside it.
  func add(
    _ kind: Kind, _ id: String, _ frame: CGRect, css: String = "", text: String = "", attributes: String = "",
    touch: (@MainActor (_Touch) -> Void)? = nil, action: (@MainActor () -> Void)? = nil, content: () -> Void = {}
  ) {
    if let action { actions.append(action) }
    var attributes = attributes
    if let touch { attributes += (attributes.isEmpty ? "" : "\u{1D}") + "data-touch=\(Runtime.shared.watchTouches(id, touch))" }
    let fields = [
      id, "\(parent)", kind.rawValue,
      "\(frame.minX - parentOrigin.x)", "\(frame.minY - parentOrigin.y)", "\(frame.width)", "\(frame.height)",
      css, text, "\(action == nil ? -1 : actions.count - 1)", attributes,
    ]
    records += fields.joined(separator: "\u{1F}") + "\u{1E}"

    let outer = (parent, parentOrigin)
    (parent, parentOrigin) = (count, frame.origin)
    count += 1
    content()
    (parent, parentOrigin) = outer
  }

  func commit() { Host.commit(records) }

  /// Stretches a frame over the edges of the screen that it touches, as backgrounds and lists do.
  func extend(_ frame: CGRect) -> CGRect {
    func touches(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.01 }
    let left = touches(frame.minX, safeArea.minX) ? screen.minX : frame.minX
    let top = touches(frame.minY, safeArea.minY) ? screen.minY : frame.minY
    let right = touches(frame.maxX, safeArea.maxX) ? screen.maxX : frame.maxX
    let bottom = touches(frame.maxY, safeArea.maxY) ? screen.maxY : frame.maxY
    return CGRect(x: left, y: top, width: right - left, height: bottom - top)
  }
}
