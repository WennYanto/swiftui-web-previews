/// Runs the app: turns its views into boxes, and does so again whenever something they read has changed.
///
/// Every update asks the whole tree again. That is simple and always right; the page then changes only the
/// boxes that differ.
@MainActor
final class Runtime {
  static let shared = Runtime()

  /// An `onAppear` or `onChange` that sets state causes another round. This many are allowed before one frame.
  private static let mostRounds = 20

  private var root: (@MainActor (Context) -> Node)?
  private var screen = CGRect.zero
  private var safeArea = CGRect.zero
  private var isDark = false

  private var isUpdating = false
  private var needsUpdate = false
  private var actions: [@MainActor () -> Void] = []

  // Kept from one update to the next, by the view's path.
  private var state: [String: AnyObject] = [:]
  private var usedState: Set<String> = []
  private var visible: [String: () -> Void] = [:]      // what to call when the view disappears
  private var nowVisible: [String: (appear: () -> Void, disappear: () -> Void)] = [:]
  private var watched: [String: Any] = [:]
  private var nowWatched: [String: Any] = [:]
  private var changes: [() -> Void] = []

  // MARK: - The page

  func start(_ root: @escaping @MainActor (Context) -> Node) {
    self.root = root
    setNeedsUpdate()
  }

  func resize(to size: CGSize, insets: EdgeInsets, isDark: Bool) {
    screen = CGRect(origin: .zero, size: size)
    safeArea = CGRect(
      x: insets.leading, y: insets.top,
      width: size.width - insets.leading - insets.trailing, height: size.height - insets.top - insets.bottom
    )
    self.isDark = isDark
    setNeedsUpdate()
  }

  func tap(_ action: Int) {
    if actions.indices.contains(action) { actions[action]() }
  }

  // MARK: - Updating

  func setNeedsUpdate() {
    guard !needsUpdate else { return }
    needsUpdate = true
    if !isUpdating { Host.schedule() }
  }

  func update() {
    guard let root, needsUpdate, screen.width > 0 else { return }
    isUpdating = true
    var node: Node?
    for round in 1...Self.mostRounds where needsUpdate {
      needsUpdate = false
      node = resolveAll(root)
      callLifecycle()
      if round == Self.mostRounds && needsUpdate { Host.log("The views keep changing their own state.") }
    }
    isUpdating = false
    if let node { draw(node) }
    if needsUpdate { Host.schedule() }
  }

  private func resolveAll(_ root: @MainActor (Context) -> Node) -> Node {
    usedState = []
    nowVisible = [:]
    nowWatched = [:]
    changes = []
    var context = Context(path: "")
    context.environment.colorScheme = isDark ? .dark : .light

    let node = withObservationTracking {
      root(context)
    } onChange: {
      MainActor.assumeIsolated { Runtime.shared.setNeedsUpdate() }
    }
    state = state.filter { usedState.contains($0.key) }
    watched = nowWatched
    return node
  }

  private func callLifecycle() {
    let gone = visible.filter { nowVisible[$0.key] == nil }
    let new = nowVisible.filter { visible[$0.key] == nil }
    visible = nowVisible.mapValues(\.disappear)
    for disappear in gone.values { disappear() }
    for id in new.keys.sorted() { new[id]?.appear() }
    for change in changes { change() }
  }

  private func draw(_ node: Node) {
    let canvas = Canvas(screen: screen, safeArea: safeArea, isDark: isDark)
    let offer = Proposal(safeArea.size)
    node.place(at: Alignment.center.place(node.size(offer), in: safeArea), offer, on: canvas)
    canvas.overlay?()
    actions = canvas.actions
    canvas.commit()
  }

  // MARK: - What views keep

  func keepState<Value>(_ key: String, initial: () -> Value) -> StateBox<Value> {
    usedState.insert(key)
    if let box = state[key] as? StateBox<Value> { return box }
    let box = StateBox(initial())
    state[key] = box
    return box
  }

  /// The picker whose menu is open, by its path.
  var openMenu: String? {
    didSet { setNeedsUpdate() }
  }

  func watchVisibility(_ id: String, appear: @escaping () -> Void, disappear: @escaping () -> Void) {
    nowVisible[id] = (appear, disappear)
  }

  func watchChanges<Value: Equatable>(
    _ id: String, of value: Value, isCalledFirst: Bool, _ action: @escaping (Value, Value) -> Void
  ) {
    nowWatched[id] = value
    if let old = watched[id] as? Value {
      if old != value { changes.append { action(old, value) } }
    } else if isCalledFirst {
      changes.append { action(value, value) }
    }
  }
}

// MARK: - Calls from the page

@_expose(wasm, "swiftweb_render") @_cdecl("swiftweb_render")
func render() { MainActor.assumeIsolated { Runtime.shared.update() } }

@_expose(wasm, "swiftweb_tap") @_cdecl("swiftweb_tap")
func tap(_ action: Int32) { MainActor.assumeIsolated { Runtime.shared.tap(Int(action)) } }

@_expose(wasm, "swiftweb_resize") @_cdecl("swiftweb_resize")
func resize(_ width: Double, _ height: Double, _ top: Double, _ bottom: Double, _ isDark: Int32) {
  MainActor.assumeIsolated {
    Runtime.shared.resize(
      to: CGSize(width: width, height: height), insets: EdgeInsets(top: top, bottom: bottom), isDark: isDark != 0
    )
  }
}

// MARK: - App

@MainActor @preconcurrency
public protocol App {
  associatedtype Body: Scene
  @SceneBuilder var body: Body { get }
  init()
}

extension App {
  public static func main() {
    // Only the main actor ever uses it, which the compiler can't see through the protocol.
    nonisolated(unsafe) let app = Self()
    Runtime.shared.start { context in
      connectProperties(of: app, context)
      return app.body.makeRoot(context.child("app"))
    }
  }
}

@MainActor @preconcurrency
public protocol Scene {
  func makeRoot(_ context: Context) -> Node
}

@MainActor
@resultBuilder
public enum SceneBuilder {
  public static func buildBlock<S: Scene>(_ scene: S) -> S { scene }
}

public struct WindowGroup<Content: View>: Scene {
  private let content: Content
  public init(@ViewBuilder content: () -> Content) { self.content = content() }
  public func makeRoot(_ context: Context) -> Node { resolveOne(content, context) }
}
