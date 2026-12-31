// MARK: - Size and position

final class FrameNode: WrapperNode {
  struct Limits {
    var least, ideal, most: Double?

    func offer(_ proposed: Double?) -> Double? {
      guard let value = proposed ?? ideal else { return nil }
      return min(max(value, least ?? -.infinity), most ?? .infinity)
    }
    func length(_ proposed: Double?, content: Double) -> Double {
      if least == nil && most == nil { return ideal ?? content }
      let wanted = proposed ?? ideal ?? content
      let low = least ?? min(content, most ?? content)
      let high = most ?? max(content, least ?? content)
      return min(max(wanted, low), max(low, high))
    }
  }

  private let width, height: Limits
  private let alignment: Alignment

  init(_ id: String, _ child: Node, width: Limits, height: Limits, alignment: Alignment) {
    (self.width, self.height, self.alignment) = (width, height, alignment)
    super.init(id, child)
  }

  private func offer(_ proposal: Proposal) -> Proposal {
    Proposal(width.offer(proposal.width), height.offer(proposal.height))
  }
  override func measure(_ proposal: Proposal) -> CGSize {
    let content = child.size(offer(proposal))
    return CGSize(width: width.length(proposal.width, content: content.width),
                  height: height.length(proposal.height, content: content.height))
  }
  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: Canvas) {
    let own = CGRect(origin: origin, size: size(proposal))
    let inner = offer(proposal)
    child.place(at: alignment.place(child.size(inner), in: own), inner, on: canvas)
  }
}

final class PaddingNode: WrapperNode {
  private let insets: EdgeInsets

  init(_ id: String, _ child: Node, _ insets: EdgeInsets) {
    self.insets = insets
    super.init(id, child)
  }

  private var across: Double { insets.leading + insets.trailing }
  private var along: Double { insets.top + insets.bottom }
  private func offer(_ proposal: Proposal) -> Proposal {
    Proposal(proposal.width.map { max(0, $0 - across) }, proposal.height.map { max(0, $0 - along) })
  }
  override func measure(_ proposal: Proposal) -> CGSize {
    let content = child.size(offer(proposal))
    return CGSize(width: content.width + across, height: content.height + along)
  }
  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: Canvas) {
    child.place(at: CGPoint(x: origin.x + insets.leading, y: origin.y + insets.top), offer(proposal), on: canvas)
  }
}

final class OffsetNode: WrapperNode {
  private let offset: CGSize
  init(_ id: String, _ child: Node, _ offset: CGSize) {
    self.offset = offset
    super.init(id, child)
  }
  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: Canvas) {
    child.place(at: CGPoint(x: origin.x + offset.width, y: origin.y + offset.height), proposal, on: canvas)
  }
}

extension View {
  public func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View {
    wrapped {
      FrameNode($1.path, $0, width: .init(least: width, ideal: width, most: width),
                height: .init(least: height, ideal: height, most: height), alignment: alignment)
    }
  }
  public func frame(
    minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil,
    minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil, alignment: Alignment = .center
  ) -> some View {
    wrapped {
      FrameNode($1.path, $0, width: .init(least: minWidth, ideal: idealWidth, most: maxWidth),
                height: .init(least: minHeight, ideal: idealHeight, most: maxHeight), alignment: alignment)
    }
  }

  public func padding(_ insets: EdgeInsets) -> some View { wrapped { PaddingNode($1.path, $0, insets) } }
  public func padding(_ edges: Edge.Set = .all, _ length: CGFloat? = nil) -> some View {
    let length = length ?? 16
    return padding(EdgeInsets(
      top: edges.contains(.top) ? length : 0, leading: edges.contains(.leading) ? length : 0,
      bottom: edges.contains(.bottom) ? length : 0, trailing: edges.contains(.trailing) ? length : 0
    ))
  }
  public func padding(_ length: CGFloat) -> some View { padding(.all, length) }

  public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some View {
    wrapped { OffsetNode($1.path, $0, CGSize(width: x, height: y)) }
  }
  public func layoutPriority(_ priority: Double) -> some View {
    wrapped {
      let node = WrapperNode($1.path, $0)
      node.priority = priority
      return node
    }
  }
}

// MARK: - Layers

/// Shows a second view behind or in front of the first, in the first one's size.
final class LayerNode: WrapperNode {
  private let layer: Node
  private let alignment: Alignment
  private let isBehind: Bool

  init(_ id: String, _ child: Node, layer: Node, alignment: Alignment, isBehind: Bool) {
    (self.layer, self.alignment, self.isBehind) = (layer, alignment, isBehind)
    super.init(id, child)
  }

  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: Canvas) {
    let own = CGRect(origin: origin, size: size(proposal))
    let offer = Proposal(own.size)
    if !isBehind { child.place(at: origin, proposal, on: canvas) }
    layer.place(at: alignment.place(layer.size(offer), in: own), offer, on: canvas)
    if isBehind { child.place(at: origin, proposal, on: canvas) }
  }
}

extension View {
  private func layer<V: View>(_ view: V, _ alignment: Alignment, isBehind: Bool) -> some View {
    wrapped { node, context in
      LayerNode(context.path, node, layer: resolveOne(view, context.child("layer"), alignment: alignment),
                alignment: alignment, isBehind: isBehind)
    }
  }

  public func background<S: ShapeStyle>(_ style: S) -> some View {
    wrapped { node, context in
      let css = style._color(in: context.environment).css(in: context.environment)
      return LayerNode(context.path, node, layer: FillNode(context.path + "/fill", css), alignment: .center, isBehind: true)
    }
  }
  @_disfavoredOverload
  public func background<V: View>(_ view: V, alignment: Alignment = .center) -> some View {
    layer(view, alignment, isBehind: true)
  }
  public func background<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View {
    layer(content(), alignment, isBehind: true)
  }
  public func overlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View {
    layer(content(), alignment, isBehind: false)
  }
  public func overlay<V: View>(_ view: V, alignment: Alignment = .center) -> some View {
    layer(view, alignment, isBehind: false)
  }
}

// MARK: - Effects

/// Puts the content in a box with a CSS effect. The layout does not change.
final class EffectNode: WrapperNode {
  private let css: (CGSize) -> String
  private let attributes: String
  private let action: (@MainActor () -> Void)?

  init(_ id: String, _ child: Node, attributes: String = "", action: (@MainActor () -> Void)? = nil,
       css: @escaping (CGSize) -> String = { _ in "" }) {
    (self.css, self.attributes, self.action) = (css, attributes, action)
    super.init(id, child)
  }

  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: Canvas) {
    let size = size(proposal)
    canvas.add(.box, id, CGRect(origin: origin, size: size), css: css(size), attributes: attributes, action: action, content: {
      child.place(at: origin, proposal, on: canvas)
    })
  }
}

extension View {
  public func cornerRadius(_ radius: CGFloat) -> some View {
    wrapped { EffectNode($1.path, $0, css: { _ in "overflow:hidden;border-radius:\(radius)px" }) }
  }
  public func clipShape<S: Shape>(_ shape: S) -> some View {
    wrapped { EffectNode($1.path, $0, css: { "clip-path:path('\(shape.path(in: CGRect(origin: .zero, size: $0)).svg)')" }) }
  }
  public func opacity(_ opacity: Double) -> some View {
    wrapped { EffectNode($1.path, $0, css: { _ in "opacity:\(opacity)" }) }
  }
  public func shadow(
    color: Color = Color(white: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0
  ) -> some View {
    wrapped { node, context in
      let css = color.css(in: context.environment)
      return EffectNode(context.path, node, css: { _ in "filter:drop-shadow(\(x)px \(y)px \(radius)px \(css))" })
    }
  }
}

// MARK: - Style

extension View {
  public func font(_ font: Font?) -> some View { inheriting { $0.environment.font = font } }
  public func fontWeight(_ weight: Font.Weight?) -> some View { inheriting { $0.environment.fontWeight = weight } }
  public func bold() -> some View { fontWeight(.bold) }
  public func foregroundColor(_ color: Color?) -> some View { inheriting { $0.environment.foreground = color } }
  public func foregroundStyle<S: ShapeStyle>(_ style: S) -> some View {
    inheriting { $0.environment.foreground = style._color(in: $0.environment) }
  }
  public func lineLimit(_ limit: Int?) -> some View { inheriting { $0.environment.lineLimit = limit } }
  public func multilineTextAlignment(_ alignment: TextAlignment) -> some View {
    inheriting { $0.environment.multilineTextAlignment = alignment }
  }
}

// MARK: - Events

extension View {
  public func onAppear(perform action: (() -> Void)? = nil) -> some View {
    inheriting { Runtime.shared.watchVisibility($0.path + ".appear", appear: { action?() }, disappear: {}) }
  }
  public func onDisappear(perform action: (() -> Void)? = nil) -> some View {
    inheriting { Runtime.shared.watchVisibility($0.path + ".disappear", appear: {}, disappear: { action?() }) }
  }
  public func onChange<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping (V, V) -> Void) -> some View {
    inheriting { Runtime.shared.watchChanges($0.path + ".change", of: value, isCalledFirst: initial, action) }
  }
  public func onChange<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping () -> Void) -> some View {
    onChange(of: value, initial: initial) { _, _ in action() }
  }
  public func onTapGesture(perform action: @escaping @MainActor () -> Void) -> some View {
    wrapped { EffectNode($1.path, $0, action: action) }
  }
}

public struct Button<Label: View>: View {
  private let action: @MainActor () -> Void
  private let label: Label

  public init(action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> Label) {
    (self.action, self.label) = (action, label())
  }
  public init(_ title: LocalizedStringKey, action: @escaping @MainActor () -> Void) where Label == Text {
    (self.action, self.label) = (action, Text(title))
  }
  public var body: some View { label.foregroundColor(.accentColor).onTapGesture(perform: action) }
}

// MARK: - Accessibility

extension View {
  public func accessibilityHidden(_ isHidden: Bool) -> some View {
    wrapped { EffectNode($1.path, $0, attributes: isHidden ? "aria-hidden=true" : "") }
  }
  public func accessibilityLabel(_ label: LocalizedStringKey) -> some View {
    wrapped { EffectNode($1.path, $0, attributes: "aria-label=\(label.text)") }
  }
}
