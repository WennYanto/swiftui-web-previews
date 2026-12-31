/// Names a value that many features share, and says what it is at first.
public protocol SharedReaderKey<Value>: Sendable {
  associatedtype Value: Sendable
  var id: String { get }
  var initial: Value? { get }
}
/// A key whose value may also be changed.
public protocol SharedKey<Value>: SharedReaderKey {}

public struct InMemoryKey<Value: Sendable>: SharedKey {
  public let id: String
  public var initial: Value? { nil }
  public static func inMemory(_ name: String) -> Self { Self(id: "memory/" + name) }
}

/// Kept in memory only: a preview starts afresh each time it runs.
public struct AppStorageKey<Value: Sendable>: SharedKey {
  public let id: String
  public var initial: Value? { nil }
  public static func appStorage(_ name: String) -> Self { Self(id: "storage/" + name) }
}

public struct _SharedKeyDefault<Base: SharedReaderKey>: SharedReaderKey {
  public let id: String
  public let initial: Base.Value?
  public static subscript(_ key: Base, default value: @autoclosure () -> Base.Value) -> Self { Self(id: key.id, initial: value()) }
}
extension _SharedKeyDefault: SharedKey where Base: SharedKey {}
extension SharedReaderKey {
  public typealias Default = _SharedKeyDefault<Self>
}

/// Where a shared value lives. Everyone who uses the same key gets the same box.
final class SharedBox<Value: Sendable>: Observable, @unchecked Sendable {      // safe: the browser gives Swift one thread
  private let registrar = ObservationRegistrar()
  private var current: Value
  private init(_ value: Value) { current = value }

  static func find(_ key: some SharedReaderKey<Value>) -> SharedBox {
    if let box = allBoxes[key.id] as? SharedBox { return box }
    guard let initial = key.initial else { fatalError("The shared value \(key.id) needs a default.") }
    let box = SharedBox(initial)
    allBoxes[key.id] = box
    return box
  }

  var value: Value {
    get {
      registrar.access(self, keyPath: \.value)
      return current
    }
    _modify {
      registrar.willSet(self, keyPath: \.value)
      yield &current
      registrar.didSet(self, keyPath: \.value)
    }
  }
}
nonisolated(unsafe) private var allBoxes: [String: AnyObject] = [:]

@propertyWrapper
public struct Shared<Value: Sendable>: Sendable {
  private let box: SharedBox<Value>
  public init(_ key: some SharedKey<Value>) { box = .find(key) }
  public var wrappedValue: Value { box.value }
  public var projectedValue: Self {
    get { self }
    set { self = newValue }
  }
  public func withLock<R>(_ change: (inout Value) throws -> R) rethrows -> R { try change(&box.value) }
}
extension Shared: Equatable where Value: Equatable {
  public static func == (a: Self, b: Self) -> Bool { a.wrappedValue == b.wrappedValue }
}

@propertyWrapper
public struct SharedReader<Value: Sendable>: Sendable {
  private let box: SharedBox<Value>
  @_disfavoredOverload
  public init(_ key: some SharedReaderKey<Value>) { box = .find(key) }
  public init(_ key: some SharedKey<Value>) { box = .find(key) }
  public var wrappedValue: Value { box.value }
  public var projectedValue: Self { self }
}
extension SharedReader: Equatable where Value: Equatable {
  public static func == (a: Self, b: Self) -> Bool { a.wrappedValue == b.wrappedValue }
}
