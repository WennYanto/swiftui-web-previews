/// A property that a view reads while its `body` runs, such as `@State`.
public protocol DynamicProperty {}

/// Called before each `body`, so the property can find the value it kept.
protocol Connectable: DynamicProperty {
  @MainActor func connect(_ context: Context, key: String)
}

@MainActor
func connectProperties(of view: Any, _ context: Context) {
  for child in Mirror(reflecting: view).children {
    guard let property = child.value as? any Connectable else { continue }
    property.connect(context, key: context.path + "." + (child.label ?? ""))
  }
}

final class StateBox<Value> {
  var value: Value
  init(_ value: Value) { self.value = value }
}

// Views run on the main actor and the browser gives Swift one thread, so sharing these is safe.
final class Link<Value>: @unchecked Sendable {
  var value: Value
  init(_ value: Value) { self.value = value }
}

private func setNeedsUpdate() { MainActor.assumeIsolated { Runtime.shared.setNeedsUpdate() } }

@propertyWrapper
public struct State<Value>: Connectable {
  private let box: Link<StateBox<Value>>

  public init(wrappedValue: Value) { box = Link(StateBox(wrappedValue)) }
  public init(initialValue: Value) { self.init(wrappedValue: initialValue) }

  public var wrappedValue: Value {
    get { box.value.value }
    nonmutating set {
      box.value.value = newValue
      setNeedsUpdate()
    }
  }
  public var projectedValue: Binding<Value> {
    Binding(get: { wrappedValue }, set: { wrappedValue = $0 })
  }

  func connect(_ context: Context, key: String) {
    let initial = box.value.value
    box.value = Runtime.shared.keepState(key) { initial }
  }
}

@propertyWrapper @dynamicMemberLookup
public struct Binding<Value>: DynamicProperty {
  private let get: () -> Value
  private let set: (Value) -> Void

  public init(get: @escaping () -> Value, set: @escaping (Value) -> Void) { (self.get, self.set) = (get, set) }
  public static func constant(_ value: Value) -> Binding { Binding(get: { value }, set: { _ in }) }

  public var wrappedValue: Value {
    get { get() }
    nonmutating set { set(newValue) }
  }
  public var projectedValue: Binding { self }
  public subscript<Part>(dynamicMember path: WritableKeyPath<Value, Part>) -> Binding<Part> {
    Binding<Part>(get: { get()[keyPath: path] }, set: { var value = get(); value[keyPath: path] = $0; set(value) })
  }
}

// MARK: - Environment

public protocol EnvironmentKey {
  associatedtype Value
  static var defaultValue: Value { get }
}

public struct EnvironmentValues {
  private var values: [ObjectIdentifier: Any] = [:]
  var objects: [ObjectIdentifier: AnyObject] = [:]

  public init() {}

  public subscript<K: EnvironmentKey>(key: K.Type) -> K.Value {
    get { values[ObjectIdentifier(key)] as? K.Value ?? K.defaultValue }
    set { values[ObjectIdentifier(key)] = newValue }
  }

  public var colorScheme: ColorScheme = .light
  public var dismiss = DismissAction()
  public var font: Font?
  public var isEnabled = true
  public var lineLimit: Int?
  public var multilineTextAlignment = TextAlignment.leading
  var fontWeight: Font.Weight?
  var foreground: Color?
}

public enum ColorScheme: Sendable, CaseIterable { case light, dark }

public struct DismissAction {
  /// Nothing can be dismissed yet: there are no sheets or pushed pages.
  public func callAsFunction() {}
}

@propertyWrapper
public struct Environment<Value>: Connectable {
  private let read: (EnvironmentValues) -> Value
  private let values = Link(EnvironmentValues())

  public init(_ path: KeyPath<EnvironmentValues, Value>) { read = { $0[keyPath: path] } }
  public init(_ type: Value.Type) where Value: AnyObject & Observable {
    read = {
      guard let object = $0.objects[ObjectIdentifier(type)] as? Value else {
        fatalError("No \(type) in the environment. Add .environment(_:) to a view above this one.")
      }
      return object
    }
  }

  public var wrappedValue: Value { read(values.value) }
  func connect(_ context: Context, key: String) { values.value = context.environment }
}

extension View {
  public func environment<T: AnyObject & Observable>(_ object: T?) -> some View {
    inheriting { $0.environment.objects[ObjectIdentifier(T.self)] = object }
  }
  public func environment<V>(_ path: WritableKeyPath<EnvironmentValues, V>, _ value: V) -> some View {
    inheriting { $0.environment[keyPath: path] = value }
  }
}

// MARK: - AppStorage

/// A value that the browser keeps after the page closes.
@propertyWrapper
public struct AppStorage<Value>: DynamicProperty {
  private let key: String
  private let initial: Value
  private let read: (String) -> Value?
  private let write: (Value) -> String?

  private init(key: String, _ initial: Value, read: @escaping (String) -> Value?, write: @escaping (Value) -> String?) {
    (self.key, self.initial, self.read, self.write) = (key, initial, read, write)
  }

  public var wrappedValue: Value {
    get { Host.load(key).flatMap(read) ?? initial }
    nonmutating set {
      Host.save(write(newValue), for: key)
      setNeedsUpdate()
    }
  }
  public var projectedValue: Binding<Value> {
    Binding(get: { wrappedValue }, set: { wrappedValue = $0 })
  }

  public init(wrappedValue: Value, _ key: String) where Value == Bool {
    self.init(key: key, wrappedValue, read: { Bool($0) }, write: { "\($0)" })
  }
  public init(wrappedValue: Value, _ key: String) where Value == Int {
    self.init(key: key, wrappedValue, read: { Int($0) }, write: { "\($0)" })
  }
  public init(wrappedValue: Value, _ key: String) where Value == Double {
    self.init(key: key, wrappedValue, read: { Double($0) }, write: { "\($0)" })
  }
  public init(wrappedValue: Value, _ key: String) where Value == String {
    self.init(key: key, wrappedValue, read: { $0 }, write: { $0 })
  }
  public init(wrappedValue: Value, _ key: String) where Value: RawRepresentable, Value.RawValue == String {
    self.init(key: key, wrappedValue, read: { Value(rawValue: $0) }, write: { $0.rawValue })
  }
  public init(wrappedValue: Value, _ key: String) where Value: RawRepresentable, Value.RawValue == Int {
    self.init(key: key, wrappedValue, read: { Int($0).flatMap(Value.init) }, write: { "\($0.rawValue)" })
  }
  public init(_ key: String) where Value == Data? {
    self.init(key: key, nil, read: { Data(base64Encoded: $0) }, write: { $0?.base64EncodedString() })
  }
}
