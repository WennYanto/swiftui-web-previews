@_exported import SwiftUI

public typealias StoreOf<R: Reducer> = Store<R.State, R.Action>

/// Holds a feature's state and runs its reducer. A scoped store shows a part of another store.
@MainActor @dynamicMemberLookup
public final class Store<State, Action>: Observable {
  private let read: () -> State
  private let dispatch: (Action) -> StoreTask

  private init(read: @escaping () -> State, dispatch: @escaping (Action) -> StoreTask) {
    (self.read, self.dispatch) = (read, dispatch)
  }

  public convenience init<R: Reducer<State, Action>>(initialState: State, @ReducerBuilder<State, Action> reducer: () -> R) {
    let core = Core(initialState, reducer())
    self.init(read: { core.state }, dispatch: { core.send($0) })
  }

  public var state: State { read() }
  public subscript<Value>(dynamicMember path: KeyPath<State, Value>) -> Value { state[keyPath: path] }

  @discardableResult
  public func send(_ action: Action) -> StoreTask { dispatch(action) }

  // MARK: - Scoping

  public func scope<Child, ChildAction>(
    state: KeyPath<State, Child>, action: CaseKeyPath<Action, ChildAction>
  ) -> Store<Child, ChildAction> {
    let path = CasePath(action)
    return Store<Child, ChildAction>(read: { self.state[keyPath: state] }, dispatch: { self.send(path.embed($0)) })
  }

  public func scope<Child, ChildAction>(
    state: KeyPath<State, Child?>, action: CaseKeyPath<Action, ChildAction>
  ) -> Store<Child, ChildAction>? {
    let path = CasePath(action)
    guard let last = self.state[keyPath: state] else { return nil }
    return scope(last: last, state: { $0[keyPath: state] }, action: { path.embed($0) })
  }

  /// For state that can go away. A view that is about to leave still sees the last value.
  public func scope<Child, ChildAction>(
    last: Child, state: @escaping (State) -> Child?, action: @escaping (ChildAction) -> Action
  ) -> Store<Child, ChildAction> {
    var last = last
    return Store<Child, ChildAction>(
      read: {
        last = state(self.state) ?? last
        return last
      },
      dispatch: { self.send(action($0)) }
    )
  }
}

extension Store where State: CaseReducerState, State.StateReducer.Action == Action {
  /// The open screen, with a store of its own.
  public var `case`: State.StateReducer.CaseScope {
    State.StateReducer.scope(self)
  }
}

/// An enum of screens. `@Reducer` writes the conformance.
public protocol CaseReducer: Reducer {
  associatedtype CaseScope
  @MainActor static func scope(_ store: Store<State, Action>) -> CaseScope
}

extension Store {
  /// For bindings, whose closures don't say that they run on the main actor.
  nonisolated fileprivate func read<Part>(_ path: KeyPath<State, Part>) -> Part {
    nonisolated(unsafe) var part: Part?
    nonisolated(unsafe) let path = path
    MainActor.assumeIsolated { part = state[keyPath: path] }
    return part!
  }
}

/// The work that an action started.
public struct StoreTask: Sendable {
  let tasks: [Task<Void, Never>]

  /// Waits until all of it is done. If the waiting task is cancelled, so is the work.
  public func finish() async {
    await withTaskCancellationHandler {
      for task in tasks { await task.value }
    } onCancel: {
      cancel()
    }
  }
  public func cancel() { for task in tasks { task.cancel() } }
}

/// What a store that is not scoped consists of.
@MainActor
private final class Core<State, Action>: Observable {
  private let reducer: any Reducer<State, Action>
  private let registrar = ObservationRegistrar()
  private var current: State
  private var running: [AnyHashable: [Int: Task<Void, Never>]] = [:]
  private var count = 0

  init(_ state: State, _ reducer: any Reducer<State, Action>) { (current, self.reducer) = (state, reducer) }

  var state: State {
    registrar.access(self, keyPath: \.state)
    return current
  }

  func send(_ action: Action) -> StoreTask {
    var next = current
    let effect = reducer.reduce(into: &next, action: action)
    registrar.withMutation(of: self, keyPath: \.state) { current = next }
    return StoreTask(tasks: start(effect.kind, ids: []))
  }

  private func start(_ effect: Effect<Action>.Kind, ids: [AnyHashable]) -> [Task<Void, Never>] {
    switch effect {
    case .none: return []
    case .send(let action): return send(action).tasks
    case .merge(let effects): return effects.flatMap { start($0, ids: ids) }
    case .cancel(let id):
      cancel(id)
      return []
    case .cancellable(let effect, let id, let isRestart):
      if isRestart { cancel(id) }
      return start(effect, ids: ids + [id])
    case .run(let work):
      count += 1
      let number = count
      let send = Send<Action> { [weak self] in _ = self?.send($0) }
      let task = Task {
        do { try await work(send) } catch is CancellationError {} catch { reportIssue(error) }
        for id in ids { running[id]?[number] = nil }
      }
      for id in ids { running[id, default: [:]][number] = task }
      return [task]
    }
  }

  private func cancel(_ id: AnyHashable) {
    for task in running.removeValue(forKey: id).map({ Array($0.values) }) ?? [] { task.cancel() }
  }
}

// MARK: - Bindings

extension Bindable {
  public subscript<State, Action, Part>(dynamicMember path: KeyPath<State, Part>) -> StoreBinding<State, Action, Part>
  where Value == Store<State, Action> {
    StoreBinding(store: wrappedValue, path: path)
  }

  @MainActor
  public func scope<State, Action, Child, ChildAction>(
    state: KeyPath<State, Child?>, action: CaseKeyPath<Action, PresentationAction<ChildAction>>
  ) -> Binding<Store<Child, ChildAction>?> where Value == Store<State, Action> {
    scopePresented(wrappedValue, state, action)
  }
}

extension Binding {
  @MainActor
  public func scope<State, Action, Child, ChildAction>(
    state: KeyPath<State, Child?>, action: CaseKeyPath<Action, PresentationAction<ChildAction>>
  ) -> Binding<Store<Child, ChildAction>?> where Value == Store<State, Action> {
    scopePresented(wrappedValue, state, action)
  }
}

@MainActor
private func scopePresented<State, Action, Child, ChildAction>(
  _ store: Store<State, Action>, _ state: KeyPath<State, Child?>, _ action: CaseKeyPath<Action, PresentationAction<ChildAction>>
) -> Binding<Store<Child, ChildAction>?> {
  let path = CasePath(action)
  return Binding(
    get: {
      MainActor.assumeIsolated {
        store.state[keyPath: state].map { last in
          store.scope(last: last, state: { $0[keyPath: state] }, action: { path.embed(.presented($0)) })
        }
      }
    },
    set: { new in MainActor.assumeIsolated { if new == nil { store.send(path.embed(.dismiss)) } } }
  )
}

/// A value of a store's state. `sending` says which action changes it.
public struct StoreBinding<State, Action, Value> {
  let store: Store<State, Action>
  let path: KeyPath<State, Value>

  @MainActor
  public func sending(_ action: CaseKeyPath<Action, Value>) -> Binding<Value> {
    let action = CasePath(action)
    let (store, path) = (store, path)
    return Binding(
      get: { store.read(path) },
      set: { value in MainActor.assumeIsolated { _ = store.send(action.embed(value)) } }
    )
  }
}
