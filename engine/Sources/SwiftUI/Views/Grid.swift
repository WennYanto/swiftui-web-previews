public struct Grid<Content: View>: View, Primitive {
  private let alignment: Alignment
  private let gaps: CGSize
  private let content: Content

  public init(
    alignment: Alignment = .center, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil,
    @ViewBuilder content: () -> Content
  ) {
    self.alignment = alignment
    gaps = CGSize(width: horizontalSpacing ?? 8, height: verticalSpacing ?? 8)
    self.content = content()
  }
  func makeNodes(_ context: Context) -> [Node] {
    let rows = resolve(content, context.inside("grid"))
    return [GridNode(context.path, alignment, gaps, rows.map { ($0 as? GridRowNode)?.cells ?? [$0] })]
  }
}

public struct GridRow<Content: View>: View, Primitive {
  private let content: Content
  public init(@ViewBuilder content: () -> Content) { self.content = content() }
  func makeNodes(_ context: Context) -> [Node] { [GridRowNode(context.path, resolve(content, context.child("row")))] }
}

private final class GridRowNode: Node {
  let cells: [Node]
  init(_ id: String, _ cells: [Node]) {
    self.cells = cells
    super.init(id)
  }
}

/// Every column is as wide as its widest cell.
private final class GridNode: Node {
  private let alignment: Alignment
  private let gaps: CGSize
  private let rows: [[Node]]

  init(_ id: String, _ alignment: Alignment, _ gaps: CGSize, _ rows: [[Node]]) {
    (self.alignment, self.gaps, self.rows) = (alignment, gaps, rows)
    super.init(id)
  }

  private let ideal = Proposal(nil, nil)
  private lazy var widths = (0..<(rows.map(\.count).max() ?? 0)).map { column in
    rows.compactMap { $0.indices.contains(column) ? $0[column].size(ideal).width : nil }.max() ?? 0
  }
  private lazy var heights = rows.map { $0.map { $0.size(ideal).height }.max() ?? 0 }
  private lazy var columns = widths.indices.map { column in
    rows.lazy.compactMap { $0.indices.contains(column) ? $0[column].traits.gridColumn : nil }.first ?? alignment.horizontal
  }

  override func measure(_ proposal: Proposal) -> CGSize {
    CGSize(width: widths.reduce(0, +) + gaps.width * Double(max(0, widths.count - 1)),
           height: heights.reduce(0, +) + gaps.height * Double(max(0, heights.count - 1)))
  }
  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: DrawingBoard) {
    var corner = origin
    for (row, height) in zip(rows, heights) {
      corner.x = origin.x
      for (column, cell) in row.enumerated() {
        let frame = CGRect(origin: corner, size: CGSize(width: widths[column], height: height))
        let place = Alignment(horizontal: columns[column], vertical: alignment.vertical).place(cell.size(ideal), in: frame)
        cell.place(at: place, ideal, on: canvas)
        corner.x += widths[column] + gaps.width
      }
      corner.y += height + gaps.height
    }
  }
}

extension View {
  public func gridColumnAlignment(_ alignment: HorizontalAlignment) -> some View { withTraits { $0.gridColumn = alignment } }
}
