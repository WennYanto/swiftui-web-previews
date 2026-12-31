@_exported import Observation
@_exported import SmallFoundation

/// How a feature's state changes when an action happens.
public protocol Reducer<State, Action> {
  associatedtype State
  associatedtype Action
  associatedtype Body
  @ReducerBuilder<State, Action> var body: Body { get }
  func reduce(into state: inout State, action: Action) -> Effect<Action>
}

extension Reducer where Body: Reducer, Body.State == State, Body.Action == Action {
  public func reduce(into state: inout State, action: Action) -> Effect<Action> { body.reduce(into: &state, action: action) }
}

extension Reducer where Body == Never {
  public var body: Never { fatalError("\(Self.self) has no body") }
}

public struct Reduce<State, Action>: Reducer {
  public typealias Body = Never
  private let work: (inout State, Action) -> Effect<Action>
  public init(_ work: @escaping (inout State, Action) -> Effect<Action>) { self.work = work }
  public func reduce(into state: inout State, action: Action) -> Effect<Action> { work(&state, action) }
}

@resultBuilder
public enum ReducerBuilder<State, Action> {
  public static func buildExpression<R: Reducer<State, Action>>(_ reducer: R) -> R { reducer }
  public static func buildBlock() -> Reduce<State, Action> { Reduce { _, _ in .none } }
  public static func buildPartialBlock<R: Reducer<State, Action>>(first: R) -> R { first }
  public static func buildPartialBlock<A: Reducer<State, Action>, B: Reducer<State, Action>>(
    accumulated first: A, next second: B
  ) -> Reduce<State, Action> {
    Reduce { .merge(first.reduce(into: &$0, action: $1), second.reduce(into: &$0, action: $1)) }
  }
}

/// Runs a child's reducer on a part of the state.
public struct Scope<State, Action, Child: Reducer>: Reducer {
  public typealias Body = Never
  private let state: WritableKeyPath<State, Child.State>
  private let action: CasePath<Action, Child.Action>
  private let child: Child

  public init<ChildState, ChildAction>(
    state: WritableKeyPath<State, ChildState>, action: CaseKeyPath<Action, ChildAction>,
    @ReducerBuilder<ChildState, ChildAction> child: () -> Child
  ) where Child.State == ChildState, Child.Action == ChildAction {
    (self.state, self.action, self.child) = (state, CasePath(action), child())
  }
  public func reduce(into state: inout State, action: Action) -> Effect<Action> {
    guard let childAction = self.action.extract(action) else { return .none }
    let path = self.action
    return child.reduce(into: &state[keyPath: self.state], action: childAction).map { path.embed($0) }
  }
}

// MARK: - Presentation

/// State that is there only while a screen or an alert is open. `$name` gives the wrapper itself.
@propertyWrapper
public struct Presents<State> {
  public var wrappedValue: State?
  public init(wrappedValue: State?) { self.wrappedValue = wrappedValue }
  public var projectedValue: Self {
    get { self }
    set { self = newValue }
  }
}
extension Presents: Equatable where State: Equatable {}
extension Presents: Sendable where State: Sendable {}

public enum PresentationAction<Action>: CasePathable {
  case dismiss
  case presented(Action)

  public struct AllCasePaths {
    public var dismiss: AnyCasePath<PresentationAction, Void> {
      .init(embed: { _ in .dismiss }, extract: { if case .dismiss = $0 { () } else { nil } })
    }
    public var presented: AnyCasePath<PresentationAction, Action> {
      .init(embed: { .presented($0) }, extract: { if case .presented(let action) = $0 { action } else { nil } })
    }
  }
  public static var allCasePaths: AllCasePaths { AllCasePaths() }
}
extension PresentationAction: Equatable where Action: Equatable {}
extension PresentationAction: Sendable where Action: Sendable {}

/// The state of an enum of screens. `@Reducer` writes the conformance.
public protocol CaseReducerState {
  associatedtype StateReducer: CaseReducer where StateReducer.State == Self
  var caseName: String { get }
  static func reduceCase(into state: inout Self, action: StateReducer.Action) -> Effect<StateReducer.Action>
}

extension Reducer {
  /// Runs the reducer of the open screen before this one, and ends the screen's work when it closes.
  public func ifLet<Child: CaseReducerState, ChildAction>(
    _ state: WritableKeyPath<State, Presents<Child>>, action: CaseKeyPath<Action, PresentationAction<ChildAction>>
  ) -> Reduce<State, Action> where Child.StateReducer.Action == ChildAction {
    let path = CasePath(action)
    let id = "\(Child.self)"
    return Reduce { whole, action in
      let old = whole[keyPath: state].wrappedValue?.caseName
      var effect = Effect<Action>.none
      switch path.extract(action) {
      case .presented(let childAction):
        if var child = whole[keyPath: state].wrappedValue {
          effect = Child.reduceCase(into: &child, action: childAction).map { path.embed(.presented($0)) }
          whole[keyPath: state].wrappedValue = child
        }
      case .dismiss: whole[keyPath: state].wrappedValue = nil
      case nil: break
      }
      let own = self.reduce(into: &whole, action: action)
      let hasClosed = old != whole[keyPath: state].wrappedValue?.caseName
      return hasClosed ? .merge(.cancel(id: id), own) : .merge(effect.cancellable(id: id), own)
    }
  }

  /// An alert closes as soon as one of its buttons is tapped.
  public func ifLet<ChildAction>(
    _ state: WritableKeyPath<State, Presents<AlertState<ChildAction>>>,
    action: CaseKeyPath<Action, PresentationAction<ChildAction>>
  ) -> Reduce<State, Action> {
    let path = CasePath(action)
    return Reduce { whole, action in
      if path.extract(action) != nil { whole[keyPath: state].wrappedValue = nil }
      return self.reduce(into: &whole, action: action)
    }
  }
}
