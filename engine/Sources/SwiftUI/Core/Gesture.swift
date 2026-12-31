/// One finger, or the mouse, on a view. Places are measured from the view's corner.
public struct _Touch {
  enum Phase: Int32 { case began, moved, ended, cancelled }
  var phase: Phase
  var location: CGPoint
}

/// What a gesture remembers from one touch to the next.
public final class _GestureMemory {
  var start: CGPoint?
  var isActive = false
}

@MainActor @preconcurrency
public protocol Gesture<Value> {
  associatedtype Value
  func _receive(_ touch: _Touch, _ memory: _GestureMemory, changed: (Value) -> Void, ended: (Value) -> Void, reset: () -> Void)
}

public struct DragGesture: Gesture {
  public struct Value: Equatable, Sendable {
    public var startLocation, location: CGPoint
    public var translation: CGSize { CGSize(width: location.x - startLocation.x, height: location.y - startLocation.y) }
  }
  private let least: Double
  public init(minimumDistance: CGFloat = 10) { least = minimumDistance }

  public func _receive(
    _ touch: _Touch, _ memory: _GestureMemory, changed: (Value) -> Void, ended: (Value) -> Void, reset: () -> Void
  ) {
    if touch.phase == .began { (memory.start, memory.isActive) = (touch.location, false) }
    guard let start = memory.start else { return }
    let value = Value(startLocation: start, location: touch.location)
    if !memory.isActive {
      let (x, y) = (value.translation.width, value.translation.height)
      memory.isActive = touch.phase != .cancelled && x * x + y * y >= least * least
    }
    switch touch.phase {
    case .began, .moved: if memory.isActive { changed(value) }
    case .ended, .cancelled:
      if memory.isActive {
        if touch.phase == .ended { ended(value) }
        reset()
      }
      (memory.start, memory.isActive) = (nil, false)
    }
  }
}

public struct _GestureListener<Base: Gesture>: Gesture {
  let base: Base
  var onChanged: ((Base.Value) -> Void)?
  var onEnded: ((Base.Value) -> Void)?
  var onReset: (() -> Void)?

  public func _receive(
    _ touch: _Touch, _ memory: _GestureMemory, changed: (Base.Value) -> Void, ended: (Base.Value) -> Void, reset: () -> Void
  ) {
    base._receive(
      touch, memory,
      changed: { onChanged?($0); changed($0) }, ended: { onEnded?($0); ended($0) }, reset: { onReset?(); reset() }
    )
  }
}

/// Holds a value while a gesture goes on, and goes back to the first value by itself.
@propertyWrapper
public struct GestureState<Value>: Connectable {
  private let state: State<Value>
  private let initial: Value

  public init(wrappedValue: Value) { (state, initial) = (State(wrappedValue: wrappedValue), wrappedValue) }
  public var wrappedValue: Value { state.wrappedValue }
  public var projectedValue: GestureState { self }

  func connect(_ context: Context, key: String) { state.connect(context, key: key) }
  func change(_ work: (inout Value) -> Void) {
    var value = state.wrappedValue
    work(&value)
    state.wrappedValue = value
  }
  func reset() { state.wrappedValue = initial }
}

public struct Transaction { public init() {} }

extension Gesture {
  public func onChanged(_ action: @escaping (Value) -> Void) -> _GestureListener<Self> { .init(base: self, onChanged: action) }
  public func onEnded(_ action: @escaping (Value) -> Void) -> _GestureListener<Self> { .init(base: self, onEnded: action) }
  public func updating<S>(
    _ state: GestureState<S>, body: @escaping (Value, inout S, inout Transaction) -> Void
  ) -> _GestureListener<Self> {
    .init(base: self, onChanged: { value in
      state.change { held in
        var transaction = Transaction()
        body(value, &held, &transaction)
      }
    }, onReset: { state.reset() })
  }
}

extension View {
  public func gesture<G: Gesture>(_ gesture: G) -> some View {
    wrapped { node, context in
      let memory = Runtime.shared.keepState(context.path + ".gesture") { _GestureMemory() }.value
      return EffectNode(context.path, node, touch: {
        gesture._receive($0, memory, changed: { _ in }, ended: { _ in }, reset: {})
      })
    }
  }
}

// MARK: - Animation

public struct Animation: Sendable {
  let seconds: Double
  public static let `default` = Animation(seconds: 0.35)
  public static func spring(duration: Double = 0.5, bounce: Double = 0) -> Animation { Animation(seconds: duration) }
  public static func easeInOut(duration: Double) -> Animation { Animation(seconds: duration) }
  public static func easeOut(duration: Double) -> Animation { Animation(seconds: duration) }
  public static func linear(duration: Double) -> Animation { Animation(seconds: duration) }
}

/// The page moves everything that differs on the next screen there in this time. All curves look the same.
@MainActor
public func withAnimation<R>(_ animation: Animation? = .default, _ change: () throws -> R) rethrows -> R {
  Runtime.shared.animation = animation
  return try change()
}
