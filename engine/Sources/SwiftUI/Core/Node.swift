/// The size a parent offers a child. `nil` asks for the child's ideal size.
struct Proposal: Hashable {
  var width: Double?
  var height: Double?

  init(_ width: Double?, _ height: Double?) { (self.width, self.height) = (width, height) }
  init(_ size: CGSize) { self.init(size.width, size.height) }

  subscript(axis: Axis) -> Double? {
    get { axis == .horizontal ? width : height }
    set { if axis == .horizontal { width = newValue } else { height = newValue } }
  }
}

extension CGSize {
  subscript(axis: Axis) -> Double {
    get { axis == .horizontal ? width : height }
    set { if axis == .horizontal { width = newValue } else { height = newValue } }
  }
}

struct Traits {
  /// The value set by `.tag(_:)`.
  var tag: AnyHashable?
  /// What a tap anywhere on the form row does, and whether that opens a page.
  var rowAction: (@MainActor () -> Void)?
  var opensPage = false
  /// Where the line under a form row starts: at the text of a label, not at its icon.
  var separatorInset = 0.0
  var rowBackground: Node?
  var gridColumn: HorizontalAlignment?
  /// Of views that overlap, the one with the highest number is in front.
  var zIndex = 0.0
}

/// One box of the layout. Views become nodes, and nodes draw themselves on a `DrawingBoard`.
///
/// Layout works as in SwiftUI: a parent proposes a size, the child answers with the size it takes,
/// and the parent decides where the child goes.
@MainActor
public class Node {
  let id: String
  var priority = 0.0
  /// True for a spacer, also inside a frame or another modifier.
  var isSpacer = false
  /// What a form or a picker needs to know about a view inside it.
  var traits = Traits()
  private var sizes: [Proposal: CGSize] = [:]

  init(_ id: String) { self.id = id }

  /// The size this node takes. Asking again for the same proposal is free.
  final func size(_ proposal: Proposal) -> CGSize {
    if let known = sizes[proposal] { return known }
    let size = measure(proposal)
    sizes[proposal] = size
    return size
  }

  /// The text inside, for screen readers.
  var spokenText: String { "" }

  func measure(_ proposal: Proposal) -> CGSize { .zero }
  func place(at origin: CGPoint, _ proposal: Proposal, on canvas: DrawingBoard) {}
}

/// A node around one other node. By default it changes nothing.
class WrapperNode: Node {
  let child: Node

  init(_ id: String, _ child: Node) {
    self.child = child
    super.init(id)
    priority = child.priority
    isSpacer = child.isSpacer
    traits = child.traits
  }

  override var spokenText: String { child.spokenText }
  override func measure(_ proposal: Proposal) -> CGSize { child.size(proposal) }
  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: DrawingBoard) {
    child.place(at: origin, proposal, on: canvas)
  }
}

// MARK: - Stacks

/// HStack and VStack.
final class StackNode: Node {
  private let axis: Axis
  private let alignment: Double
  /// The space after each child.
  private let gaps: [Double]
  private let children: [Node]
  private var plans: [Proposal: [CGSize]] = [:]

  private var cross: Axis { axis == .horizontal ? .vertical : .horizontal }

  init(_ id: String, axis: Axis, alignment: Double, spacing: Double?, children: [Node]) {
    self.axis = axis
    self.alignment = alignment
    self.gaps = children.indices.map { index in
      guard index + 1 < children.count else { return 0 }
      // A spacer is all the space there is, unless the stack asks for more.
      return spacing ?? (children[index].isSpacer || children[index + 1].isSpacer ? 0 : 8)
    }
    self.children = children
    super.init(id)
    for case let spacer as SpacerNode in children { spacer.axis = axis }
    if axis == .horizontal { traits.separatorInset = children.first?.traits.separatorInset ?? 0 }
  }

  override var spokenText: String { children.map(\.spokenText).filter { !$0.isEmpty }.joined(separator: " ") }

  /// What each child is offered along the stack.
  ///
  /// The least flexible children choose first, and each is offered an equal share of what is left.
  /// Of children that can grow without limit, the one that needs most goes first.
  /// Children with a higher priority choose before all others.
  private func plan(_ proposal: Proposal) -> [Proposal] {
    var offers = Array(repeating: proposal, count: children.count)
    guard var left = proposal[axis] else { return offers }
    left -= gaps.reduce(0, +)

    func length(_ index: Int, offered: Double) -> Double {
      var offer = proposal
      offer[axis] = offered
      return children[index].size(offer)[axis]
    }
    let least = children.indices.map { length($0, offered: 0) }
    let flexibility = children.indices.map { length($0, offered: .infinity) - least[$0] }

    for priority in Set(children.map(\.priority)).sorted(by: >) {
      let group = children.indices.filter { children[$0].priority == priority }
        .sorted { (flexibility[$0], -least[$0], $0) < (flexibility[$1], -least[$1], $1) }
      let reserved = children.indices.filter { children[$0].priority < priority }.reduce(0) { $0 + least[$1] }
      for (position, index) in group.enumerated() {
        let share = max(0, left - reserved) / Double(group.count - position)
        offers[index][axis] = share
        left -= length(index, offered: share)
      }
    }
    return offers
  }

  override func measure(_ proposal: Proposal) -> CGSize {
    var size = CGSize.zero
    for (child, offer) in zip(children, plan(proposal)) {
      let childSize = child.size(offer)
      size[axis] += childSize[axis]
      size[cross] = max(size[cross], childSize[cross])
    }
    size[axis] += gaps.reduce(0, +)
    return size
  }

  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: DrawingBoard) {
    let own = size(proposal)
    // Without a height of its own, a row gives every child the height of the tallest. Columns likewise.
    var proposal = proposal
    proposal[cross] = proposal[cross] ?? own[cross]
    var position = 0.0
    for ((child, offer), gap) in zip(zip(children, plan(proposal)), gaps) {
      let childSize = child.size(offer)
      let across = (own[cross] - childSize[cross]) * alignment
      child.place(
        at: axis == .horizontal
          ? CGPoint(x: origin.x + position, y: origin.y + across)
          : CGPoint(x: origin.x + across, y: origin.y + position),
        offer, on: canvas
      )
      position += childSize[axis] + gap
    }
  }
}

final class SpacerNode: Node {
  var axis: Axis?
  private let least: Double

  init(_ id: String, least: Double) {
    self.least = least
    super.init(id)
    priority = -.infinity
    isSpacer = true
  }

  override func measure(_ proposal: Proposal) -> CGSize {
    var size = CGSize(width: max(least, proposal.width ?? least), height: max(least, proposal.height ?? least))
    if axis == .horizontal { size.height = 0 }
    if axis == .vertical { size.width = 0 }
    return size
  }
}

/// ZStack: as large as its largest child. The others are then offered that size.
final class OverlapNode: Node {
  private let alignment: Alignment
  private let children: [Node]

  init(_ id: String, alignment: Alignment, children: [Node]) {
    self.alignment = alignment
    self.children = children
    super.init(id)
  }

  override func measure(_ proposal: Proposal) -> CGSize {
    children.map { $0.size(proposal) }.reduce(.zero) {
      CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height))
    }
  }

  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: DrawingBoard) {
    let own = CGRect(origin: origin, size: size(proposal))
    for (_, child) in children.enumerated().sorted(by: { ($0.element.traits.zIndex, $0.offset) < ($1.element.traits.zIndex, $1.offset) }) {
      let offer = Proposal(own.size)
      child.place(at: alignment.place(child.size(offer), in: own), offer, on: canvas)
    }
  }
}
