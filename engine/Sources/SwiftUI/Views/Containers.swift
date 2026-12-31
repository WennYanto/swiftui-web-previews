public struct HStack<Content: View>: View, Primitive {
  private let alignment: VerticalAlignment
  private let spacing: Double?
  private let content: Content

  public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
    (self.alignment, self.spacing, self.content) = (alignment, spacing, content())
  }
  func makeNodes(_ context: Context) -> [Node] {
    [StackNode(context.path, axis: .horizontal, alignment: alignment.rawValue, spacing: spacing,
               children: resolve(content, context.inside("h")))]
  }
}

public struct VStack<Content: View>: View, Primitive {
  private let alignment: HorizontalAlignment
  private let spacing: Double?
  private let content: Content

  public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
    (self.alignment, self.spacing, self.content) = (alignment, spacing, content())
  }
  func makeNodes(_ context: Context) -> [Node] {
    [StackNode(context.path, axis: .vertical, alignment: alignment.rawValue, spacing: spacing,
               children: resolve(content, context.inside("v")))]
  }
}

public struct ZStack<Content: View>: View, Primitive {
  private let alignment: Alignment
  private let content: Content

  public init(alignment: Alignment = .center, @ViewBuilder content: () -> Content) {
    (self.alignment, self.content) = (alignment, content())
  }
  func makeNodes(_ context: Context) -> [Node] {
    [OverlapNode(context.path, alignment: alignment, children: resolve(content, context.inside("z")))]
  }
}

public struct Spacer: View, Primitive {
  private let least: Double
  public init(minLength: CGFloat? = nil) { least = minLength ?? 8 }
  func makeNodes(_ context: Context) -> [Node] { [SpacerNode(context.path, least: least)] }
}

// MARK: - ScrollView

public struct ScrollView<Content: View>: View, Primitive {
  private let axis: Axis
  private let content: Content

  public init(_ axes: Axis.Set = .vertical, @ViewBuilder content: () -> Content) {
    axis = axes.contains(.vertical) ? .vertical : .horizontal
    self.content = content()
  }
  func makeNodes(_ context: Context) -> [Node] {
    let content = StackNode(context.path + "/s", axis: axis, alignment: 0.5, spacing: nil, children: resolve(content, context.child("s")))
    return [ScrollNode(context.path, content, axis: axis)]
  }
}

/// The browser does the scrolling itself, so it feels like any other page.
final class ScrollNode: WrapperNode {
  private let axis: Axis

  init(_ id: String, _ content: Node, axis: Axis) {
    self.axis = axis
    super.init(id, content)
  }

  private func offer(_ size: CGSize) -> Proposal {
    var offer = Proposal(size)
    offer[axis] = nil
    return offer
  }

  override func measure(_ proposal: Proposal) -> CGSize {
    var free = proposal
    free[axis] = nil
    let content = child.size(free)
    return CGSize(width: proposal.width ?? content.width, height: proposal.height ?? content.height)
  }

  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: DrawingBoard) {
    let frame = CGRect(origin: origin, size: size(proposal))
    let content = child.size(offer(frame.size))
    // Under the bars, content scrolls through but starts below them.
    let view = canvas.extend(frame)
    canvas.add(.scroll, id, view, css: axis == .vertical ? "overflow-y:auto" : "overflow-x:auto", content: {
      let end = CGRect(
        origin: view.origin,
        size: axis == .vertical
          ? CGSize(width: view.width, height: content.height + view.height - frame.height)
          : CGSize(width: content.width + view.width - frame.width, height: view.height)
      )
      canvas.add(.box, id + "/end", end, content: {
        let across = axis == .vertical
          ? CGPoint(x: frame.minX + (frame.width - content.width) / 2, y: frame.minY)
          : CGPoint(x: frame.minX, y: frame.minY + (frame.height - content.height) / 2)
        child.place(at: across, offer(frame.size), on: canvas)
      })
    })
  }
}
