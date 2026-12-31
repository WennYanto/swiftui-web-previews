/// Work that a reducer asks for: another action, or something that takes time.
public struct Effect<Action>: Sendable {
  indirect enum Kind: @unchecked Sendable {      // safe: only the store, on the main actor, opens it
    case none
    case send(Action)
    case run(@Sendable (Send<Action>) async throws -> Void)
    case merge([Kind])
    case cancellable(Kind, id: AnyHashable, isRestart: Bool)
    case cancel(AnyHashable)
  }
  let kind: Kind

  public static var none: Self { Self(kind: .none) }
  public static func send(_ action: Action) -> Self { Self(kind: .send(action)) }
  public static func run(_ work: @escaping @Sendable (Send<Action>) async throws -> Void) -> Self { Self(kind: .run(work)) }
  public static func merge(_ effects: Self...) -> Self {
    let kinds = effects.map(\.kind).filter { if case .none = $0 { false } else { true } }
    return Self(kind: kinds.count == 1 ? kinds[0] : kinds.isEmpty ? .none : .merge(kinds))
  }
  public static func cancel(id: some Hashable) -> Self { Self(kind: .cancel(AnyHashable(id))) }

  public func cancellable(id: some Hashable, cancelInFlight: Bool = false) -> Self {
    if case .none = kind { return self }
    return Self(kind: .cancellable(kind, id: AnyHashable(id), isRestart: cancelInFlight))
  }

  public func map<Parent>(_ change: @escaping @Sendable (Action) -> Parent) -> Effect<Parent> {
    func map(_ kind: Kind) -> Effect<Parent>.Kind {
      switch kind {
      case .none: .none
      case .send(let action): .send(change(action))
      case .run(let work): .run { send in try await work(Send { send($0 as! Parent) } change: { change($0) }) }
      case .merge(let kinds): .merge(kinds.map(map))
      case .cancellable(let kind, let id, let isRestart): .cancellable(map(kind), id: id, isRestart: isRestart)
      case .cancel(let id): .cancel(id)
      }
    }
    return Effect<Parent>(kind: map(kind))
  }
}

/// Sends actions back to the store from inside an effect.
@MainActor
public struct Send<Action>: Sendable {
  private let send: @MainActor @Sendable (Action) -> Void

  nonisolated init(_ send: @escaping @MainActor @Sendable (Action) -> Void) { self.send = send }
  nonisolated init(_ send: @escaping @MainActor @Sendable (Any) -> Void, change: @escaping @Sendable (Action) -> Any) {
    self.send = { send(change($0)) }
  }
  public func callAsFunction(_ action: Action) {
    if !Task.isCancelled { send(action) }
  }
}
