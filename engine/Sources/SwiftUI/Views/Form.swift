/// What a form tells the views inside it.
struct FormStyle {
  var isForm = false
  /// True for views that are a whole row, and not part of one.
  var isRow = false
  var hidesBackground = false
}

public struct Form<Content: View>: View, Primitive {
  private let content: Content
  public init(@ViewBuilder content: () -> Content) { self.content = content() }

  func makeNodes(_ context: Context) -> [Node] {
    var inner = context.child("form")
    inner.environment.form = FormStyle(isForm: true, isRow: true)

    // Rows outside a section share one with their neighbours.
    var sections: [SectionNode] = []
    var loose: [Node] = []
    func closeLoose() {
      if !loose.isEmpty { sections.append(SectionNode(inner.path + "/loose\(sections.count)", rows: loose, context.environment)) }
      loose = []
    }
    for node in resolve(content, inner) {
      if let section = node as? SectionNode {
        closeLoose()
        sections.append(section)
      } else {
        loose.append(node)
      }
    }
    closeLoose()

    let list = ScrollNode(context.path + "/scroll", FormNode(inner.path, sections), axis: .vertical)
    if context.environment.form.hidesBackground { return [list] }
    let color = Color.groupedBackground.css(in: context.environment)
    return [LayerNode(context.path, list, layer: FillNode(context.path + "/fill", color), alignment: .center, isBehind: true)]
  }
}

public struct Section<Header: View, Content: View, Footer: View>: View, Primitive {
  private let header: Header
  private let content: Content
  private let footer: Footer

  public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header, @ViewBuilder footer: () -> Footer) {
    (self.header, self.content, self.footer) = (header(), content(), footer())
  }
  public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header) where Footer == EmptyView {
    self.init(content: content, header: header) { EmptyView() }
  }
  public init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) where Header == EmptyView {
    self.init(content: content, header: { EmptyView() }, footer: footer)
  }
  public init(@ViewBuilder content: () -> Content) where Header == EmptyView, Footer == EmptyView {
    self.init(content: content, header: { EmptyView() }, footer: { EmptyView() })
  }
  public init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) where Header == Text, Footer == EmptyView {
    self.init(content: content, header: { Text(title) }, footer: { EmptyView() })
  }

  func makeNodes(_ context: Context) -> [Node] {
    func text(_ view: some View, _ name: String, _ font: Font) -> Node? {
      var inner = context.inside(name)
      inner.environment.font = font
      inner.environment.foreground = .secondary
      return resolve(view, inner).isEmpty ? nil : resolveOne(view, inner, alignment: .leading)
    }
    return [SectionNode(context.path, header: text(header, "header", .headline), rows: resolve(content, context.child("rows")),
                        footer: text(footer, "footer", Font(size: 13, leading: 16)), context.environment)]
  }
}

/// The rows of a section on their card, with the texts above and below. All sizes were measured on iOS 26.
final class SectionNode: Node {
  private static let inset = 16.0
  private static let rowHeight = 52.0
  private static let rowPadding = 12.0
  private static let corner = 26.0
  private static let headerGap = 9.5
  private static let footerGap = 8.3
  private static let arrowRoom = 18.0

  let header: Node?
  let rows: [Node]
  let footer: Node?
  private let environment: EnvironmentValues

  init(_ id: String, header: Node? = nil, rows: [Node], footer: Node? = nil, _ environment: EnvironmentValues) {
    (self.header, self.rows, self.footer, self.environment) = (header, rows, footer, environment)
    super.init(id)
  }

  /// The width for texts, which start where the rows' contents do.
  private func textOffer(_ width: Double) -> Proposal { Proposal(max(0, width - 4 * Self.inset), nil) }
  private func rowOffer(_ row: Node, _ width: Double) -> Proposal {
    Proposal(max(0, width - 4 * Self.inset - (row.traits.opensPage ? Self.arrowRoom : 0)), nil)
  }
  private func height(of row: Node, _ width: Double) -> Double {
    max(Self.rowHeight, row.size(rowOffer(row, width)).height + 2 * Self.rowPadding)
  }

  override func measure(_ proposal: Proposal) -> CGSize {
    let width = proposal.width ?? 0
    var height = rows.reduce(0) { $0 + self.height(of: $1, width) }
    if let header { height += header.size(textOffer(width)).height + Self.headerGap }
    if let footer { height += footer.size(textOffer(width)).height + Self.footerGap }
    return CGSize(width: width, height: height)
  }

  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: DrawingBoard) {
    let width = proposal.width ?? 0
    let text = origin.x + 2 * Self.inset
    var y = origin.y
    if let header {
      header.place(at: CGPoint(x: text, y: y), textOffer(width), on: canvas)
      y += header.size(textOffer(width)).height + Self.headerGap
    }

    let card = CGRect(x: origin.x + Self.inset, y: y, width: width - 2 * Self.inset, height: rows.reduce(0) { $0 + height(of: $1, width) })
    canvas.add(.box, id + "/card", card, css: "overflow:hidden;border-radius:\(Self.corner)px", content: {
      for (index, row) in rows.enumerated() {
        let frame = CGRect(x: card.minX, y: y, width: card.width, height: height(of: row, width))
        draw(row, in: frame, rowOffer(row, width), isLast: index == rows.count - 1, on: canvas)
        y += frame.height
      }
    })
    footer?.place(at: CGPoint(x: text, y: y + Self.footerGap), textOffer(width), on: canvas)
  }

  private func draw(_ row: Node, in frame: CGRect, _ offer: Proposal, isLast: Bool, on canvas: DrawingBoard) {
    let left = frame.minX + Self.inset, right = frame.maxX - Self.inset
    let background = row.traits.rowBackground == nil ? "background:\(Color.groupedRow.css(in: environment))" : ""
    canvas.add(.box, row.id + "/row", frame, css: background, attributes: row.traits.rowAction == nil ? "" : "data-row=1",
               action: row.traits.rowAction, content: {
      row.traits.rowBackground?.place(at: frame.origin, Proposal(frame.size), on: canvas)
      row.place(at: CGPoint(x: left, y: frame.midY - row.size(offer).height / 2), offer, on: canvas)
      if row.traits.opensPage {
        let color = Color.tertiary.css(in: environment)
        canvas.add(.path, row.id + "/arrow", CGRect(x: right - 9.3, y: frame.midY - 6, width: 7, height: 12),
                   css: "fill:none;stroke:\(color);stroke-width:1.9;stroke-linecap:round;stroke-linejoin:round", text: "M1.2 1L6 6L1.2 11")
      }
      if !isLast {
        let start = left + row.traits.separatorInset
        canvas.add(.box, row.id + "/line", CGRect(x: start, y: frame.maxY - 1, width: right - start, height: 1),
                   css: "background:\(Color.separator.css(in: environment))")
      }
    })
  }
}

/// The sections of a form, one below the other.
final class FormNode: Node {
  private static let top = 35.0
  private static let bottom = 35.0

  private let sections: [SectionNode]

  init(_ id: String, _ sections: [SectionNode]) {
    self.sections = sections
    super.init(id)
  }

  private func gap(before index: Int) -> Double {
    let hasHeader = sections[index].header != nil
    if index == 0 { return hasHeader ? 10.3 : Self.top }
    return hasHeader ? (sections[index - 1].footer == nil ? 28 : 15.7) : 35
  }
  override func measure(_ proposal: Proposal) -> CGSize {
    let offer = Proposal(proposal.width, nil)
    return CGSize(width: proposal.width ?? 0, height: sections.indices.reduce(Self.bottom) {
      $0 + gap(before: $1) + sections[$1].size(offer).height
    })
  }
  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: DrawingBoard) {
    let offer = Proposal(proposal.width, nil)
    var y = origin.y
    for index in sections.indices {
      y += gap(before: index)
      sections[index].place(at: CGPoint(x: origin.x, y: y), offer, on: canvas)
      y += sections[index].size(offer).height
    }
  }
}

public enum Visibility: Sendable { case automatic, visible, hidden }

extension View {
  public func listRowBackground<V: View>(_ view: V?) -> some View {
    wrapped { node, context in
      // On a section, it is meant for every row.
      for (index, row) in ((node as? SectionNode)?.rows ?? [node]).enumerated() where row.traits.rowBackground == nil {
        row.traits.rowBackground = view.map { resolveOne($0, context.child("row\(index)")) }
      }
      return node
    }
  }
  public func scrollContentBackground(_ visibility: Visibility) -> some View {
    inheriting { $0.environment.form.hidesBackground = visibility == .hidden }
  }
}
