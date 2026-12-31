public struct TextState: Equatable, Sendable {
  let text: String
  public init(_ text: String) { self.text = text }
}

public struct ButtonState<Action> {
  let role: ButtonRole?
  let action: Action?
  let label: TextState
  public init(role: ButtonRole? = nil, action: Action? = nil, label: () -> TextState) {
    (self.role, self.action, self.label) = (role, action, label())
  }
}
extension ButtonState: Equatable where Action: Equatable {}
extension ButtonState: Sendable where Action: Sendable {}

public struct AlertState<Action> {
  let title: TextState
  let buttons: [ButtonState<Action>]
  public init(title: () -> TextState, @ButtonStateBuilder<Action> actions: () -> [ButtonState<Action>] = { [] }) {
    (self.title, self.buttons) = (title(), actions())
  }
}
extension AlertState: Equatable where Action: Equatable {}
extension AlertState: Sendable where Action: Sendable {}

@resultBuilder
public enum ButtonStateBuilder<Action> {
  public static func buildExpression(_ button: ButtonState<Action>) -> ButtonState<Action> { button }
  public static func buildBlock(_ buttons: ButtonState<Action>...) -> [ButtonState<Action>] { buttons }
}

extension View {
  public func alert<Action>(_ item: Binding<Store<AlertState<Action>, Action>?>) -> some View {
    let store = item.wrappedValue
    let isOpen = Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
    return alert(Text(verbatim: store?.state.title.text ?? ""), isPresented: isOpen) {
      ForEach(Array((store?.state.buttons ?? []).enumerated()), id: \.offset) { _, button in
        Button(role: button.role) {
          if let action = button.action { store?.send(action) } else { item.wrappedValue = nil }
        } label: {
          Text(verbatim: button.label.text)
        }
      }
    }
  }
}
