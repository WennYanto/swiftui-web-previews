public struct ButtonRole: Equatable, Sendable {
  let name: String
  public static let destructive = ButtonRole(name: "destructive")
  public static let cancel = ButtonRole(name: "cancel")
}

public struct ButtonStyleConfiguration {
  public struct Label: View, Primitive {
    let make: @MainActor (Context) -> [Node]
    func makeNodes(_ context: Context) -> [Node] { make(context) }
  }
  public let role: ButtonRole?
  public let label: Label
  public let isPressed: Bool
}

@MainActor @preconcurrency
public protocol ButtonStyle {
  associatedtype Body: View
  typealias Configuration = ButtonStyleConfiguration
  @ViewBuilder func makeBody(configuration: Configuration) -> Body
}

public struct Button<Label: View>: View, Primitive {
  private let role: ButtonRole?
  private let action: @MainActor () -> Void
  private let label: Label

  public init(role: ButtonRole? = nil, action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> Label) {
    (self.role, self.action, self.label) = (role, action, label())
  }
  public init(_ title: LocalizedStringKey, role: ButtonRole? = nil, action: @escaping @MainActor () -> Void) where Label == Text {
    self.init(role: role, action: action) { Text(title) }
  }
  @_disfavoredOverload
  public init<S: StringProtocol>(_ title: S, role: ButtonRole? = nil, action: @escaping @MainActor () -> Void) where Label == Text {
    self.init(role: role, action: action) { Text(title) }
  }
  public init(
    _ title: LocalizedStringKey, systemImage: String, role: ButtonRole? = nil, action: @escaping @MainActor () -> Void
  ) where Label == SwiftUI.Label<Text, Image> {
    self.init(role: role, action: action) { SwiftUI.Label(title, systemImage: systemImage) }
  }

  func makeNodes(_ context: Context) -> [Node] {
    if let style = context.environment.buttonStyle { return [makeStyled(style, context)] }
    var context = context
    let own = context.environment.foreground ?? context.environment.tint ?? .accentColor
    context.environment.foreground = context.environment.isEnabled ? role == .destructive ? .red : own : .tertiary
    return makeButton(label, context, action)
  }

  private func makeStyled<S: ButtonStyle>(_ style: S, _ context: Context) -> Node {
    let isPressed = Runtime.shared.keepState(context.path + ".press") { false }
    let label = label
    connectProperties(of: style, context)
    let configuration = ButtonStyleConfiguration(
      role: role, label: .init { resolve(label, $0.child("label")) }, isPressed: isPressed.value
    )
    let node = resolveOne(style.makeBody(configuration: configuration), context.inside("style"))
    guard context.environment.isEnabled else { return node }
    return EffectNode(context.path, node, touch: { touch in
      isPressed.value = touch.phase == .began || touch.phase == .moved
      Runtime.shared.setNeedsUpdate()
    }, action: action)
  }
}

public struct IconOnlyLabelStyle: Sendable {
  public static let iconOnly = IconOnlyLabelStyle()
}

extension View {
  public func buttonStyle<S: ButtonStyle>(_ style: S) -> some View { inheriting { $0.environment.buttonStyle = style } }
  public func labelStyle(_ style: IconOnlyLabelStyle) -> some View { inheriting { $0.environment.isIconOnly = true } }
}

// MARK: - ProgressView and Slider

public struct ProgressView: View {
  private let title: LocalizedStringKey?
  public init() { title = nil }
  public init(_ title: LocalizedStringKey) { self.title = title }
  public var body: some View {
    VStack(spacing: 8) {
      Spinner().frame(width: 20, height: 20)
      if let title { Text(title) }
    }
  }
}

private struct Spinner: View, Primitive {
  func makeNodes(_ context: Context) -> [Node] {
    let color = (context.environment.tint ?? .secondary).css(in: context.environment)
    return [EffectNode(context.path, FillNode(context.path + "/fill", "transparent"), attributes: "data-spinner=", css: { _ in
      "border-radius:50%;border:2.5px solid \(color);border-right-color:transparent;box-sizing:border-box"
    })]
  }
}

public struct Slider: View, Primitive {
  private let value: Binding<Double>
  private let range: ClosedRange<Double>
  private let onEditingChanged: (Bool) -> Void

  public init(value: Binding<Double>, in range: ClosedRange<Double> = 0...1, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
    (self.value, self.range, self.onEditingChanged) = (value, range, onEditingChanged)
  }
  func makeNodes(_ context: Context) -> [Node] {
    let span = range.upperBound - range.lowerBound
    let share = span > 0 ? min(1, max(0, (value.wrappedValue - range.lowerBound) / span)) : 0
    let tint = (context.environment.tint ?? .accentColor).css(in: context.environment)
    let (value, range, onEditingChanged) = (value, range, onEditingChanged)
    return [SliderNode(context.path, share, tint: tint, Color.tertiary.css(in: context.environment)) { share, isHeld in
      if let share { value.wrappedValue = range.lowerBound + share * (range.upperBound - range.lowerBound) }
      if let isHeld { onEditingChanged(isHeld) }
    }]
  }
}

private final class SliderNode: Node {
  private static let knob = CGSize(width: 38, height: 24)
  private static let line = 6.0
  private let share: Double
  private let tint, track: String
  private let change: @MainActor (_ share: Double?, _ isHeld: Bool?) -> Void

  init(_ id: String, _ share: Double, tint: String, _ track: String, _ change: @escaping @MainActor (Double?, Bool?) -> Void) {
    (self.share, self.tint, self.track, self.change) = (share, tint, track, change)
    super.init(id)
  }
  override func measure(_ proposal: Proposal) -> CGSize { CGSize(width: proposal.width ?? 100, height: 26) }
  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: DrawingBoard) {
    let frame = CGRect(origin: origin, size: size(proposal))
    let free = frame.width - Self.knob.width
    let left = frame.minX + free * share
    let change = change
    func line(_ name: String, _ width: Double, _ color: String) {
      canvas.add(.box, "\(id)/\(name)", CGRect(x: frame.minX, y: frame.midY - Self.line / 2, width: width, height: Self.line),
                 css: "border-radius:3px;background:\(color)")
    }
    canvas.add(.box, id, frame, attributes: "role=slider\u{1D}aria-valuenow=\(Int(share * 100))", touch: { touch in
      if touch.phase == .began { change(nil, true) }
      if touch.phase != .cancelled { change(min(1, max(0, (touch.location.x - Self.knob.width / 2) / max(1, free))), nil) }
      if touch.phase == .ended || touch.phase == .cancelled { change(nil, false) }
    }, content: {
      line("track", frame.width, track)
      line("done", left + Self.knob.width / 2 - frame.minX, tint)
      canvas.add(.box, id + "/knob", CGRect(origin: CGPoint(x: left, y: frame.midY - Self.knob.height / 2), size: Self.knob),
                 css: "border-radius:12px;background:#fff;box-shadow:0 1px 6px rgba(0,0,0,.2)")
    })
  }
}

// MARK: - Alert

extension View {
  public func alert<A: View>(_ title: Text, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View {
    let actions = actions()
    return wrapped { node, context in
      guard isPresented.wrappedValue else { return node }
      var inner = Context(path: context.path + "/alert")
      inner.environment.colorScheme = context.environment.colorScheme
      inner.environment.buttonStyle = AlertButtonStyle()
      let box = VStack(spacing: 20) {
        title.font(.body.weight(.medium)).multilineTextAlignment(.center).padding(.top, 6)
        AlertButtons(content: actions)
      }
      .padding(16).frame(width: 320).background(Color.menu.opacity(0.7)).glass(radius: 34)
      return AlertNode(context.path, node, resolveOne(box, inner))
    }
  }
}

/// Two short buttons stand side by side. Longer ones, or more of them, stand on top of each other.
private struct AlertButtons<Content: View>: View, Primitive {
  let content: Content

  func makeNodes(_ context: Context) -> [Node] {
    let spacing = 8.0, half = (320 - 2 * 16 - spacing) / 2
    let buttons = resolve(content, context.child("buttons"))
    let fits = buttons.count == 2 && buttons.allSatisfy { $0.size(Proposal(nil, nil)).width + 24 <= half }
    return [StackNode(context.path, axis: fits ? .horizontal : .vertical, alignment: 0.5, spacing: spacing, children: buttons)]
  }
}

private struct AlertButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.body.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
      .foregroundStyle(configuration.role == .destructive ? Color.red : .primary)
      .frame(maxWidth: .infinity, minHeight: 48)
      .background(Color.tertiary.opacity(configuration.isPressed ? 0.8 : 0.4), in: .capsule)
  }
}

private final class AlertNode: WrapperNode {
  private let alert: Node
  init(_ id: String, _ child: Node, _ alert: Node) {
    self.alert = alert
    super.init(id, child)
  }
  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: DrawingBoard) {
    child.place(at: origin, proposal, on: canvas)
    canvas.overlay = { [self] in
      canvas.add(.box, id + "/dim", canvas.screen, css: "background:rgba(0,0,0,.2)", attributes: "role=alertdialog", content: {
        let offer = Proposal(canvas.safeArea.size)
        alert.place(at: Alignment.center.place(alert.size(offer), in: canvas.screen), offer, on: canvas)
      })
    }
  }
}
