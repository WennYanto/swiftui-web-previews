// The parts that games use: a reducer, tasks, gestures and alerts.
import ComposableArchitecture
import SwiftUI

@Reducer struct Counter {
  @ObservableState struct State: Equatable {
    var count = 0
    @Presents var alert: AlertState<Action.Alert>?
  }
  enum Action {
    case addTapped, addLaterTapped, added, eraseTapped
    case alert(PresentationAction<Alert>)
    @CasePathable enum Alert { case erase }
  }

  var body: some Reducer<State, Action> {
    Reduce { state, action in
      switch action {
      case .addTapped, .added:
        state.count += 1
        return .none
      case .addLaterTapped:
        return .run { send in
          try await Task.sleep(for: .milliseconds(20))
          await send(.added)
        }
      case .eraseTapped:
        state.alert = AlertState {
          TextState("Erase?")
        } actions: {
          ButtonState(role: .destructive, action: .erase) { TextState("Erase") }
          ButtonState(role: .cancel) { TextState("Keep") }
        }
        return .none
      case .alert(.presented(.erase)):
        state.count = 0
        return .none
      case .alert:
        return .none
      }
    }
    .ifLet(\.$alert, action: \.alert)
  }
}

struct Game: View {
  @State private var store = Store(initialState: Counter.State()) { Counter() }
  @State private var place = 0.0
  @GestureState private var isHeld = false

  var body: some View {
    VStack {
      Text("Counted \(store.count)")
      Button("Add") { store.send(.addTapped) }
      Button("Add later") { store.send(.addLaterTapped) }
      Button("Erase all") { store.send(.eraseTapped) }
      Text(isHeld ? "Held at \(Int(place))" : "Free at \(Int(place))")
      Color.red.frame(width: 100, height: 50)
        .gesture(DragGesture(minimumDistance: 0).updating($isHeld) { _, held, _ in held = true }.onChanged { place = $0.location.x })
        .accessibilityLabel("Pad")
    }
    .alert($store.scope(state: \.alert, action: \.alert))
  }
}
