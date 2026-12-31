/// Something a feature needs from outside, such as a clock or a file store.
public protocol TestDependencyKey {
  associatedtype Value: Sendable = Self
  static var previewValue: Value { get }
  static var testValue: Value { get }
}
public protocol DependencyKey: TestDependencyKey {
  static var liveValue: Value { get }
}
extension TestDependencyKey {
  public static var previewValue: Value { testValue }
}
extension DependencyKey {
  public static var testValue: Value { liveValue }
}

public struct DependencyValues: Sendable {
  nonisolated(unsafe) static var current = DependencyValues()      // safe: the browser gives Swift one thread
  private var values: [ObjectIdentifier: any Sendable] = [:]

  public subscript<Key: TestDependencyKey>(key: Key.Type) -> Key.Value {
    get {
      if let value = values[ObjectIdentifier(key)] as? Key.Value { return value }
      func live<K: DependencyKey>(_ key: K.Type) -> any Sendable { K.liveValue }
      let value = (key as? any DependencyKey.Type).flatMap { live($0) as? Key.Value } ?? Key.testValue
      Self.current.values[ObjectIdentifier(key)] = value      // made once, then kept
      return value
    }
    set { values[ObjectIdentifier(key)] = newValue }
  }

  public var continuousClock: ContinuousClock { ContinuousClock() }
  public var uuid: UUIDGenerator { UUIDGenerator() }
  public var withRandomNumberGenerator: WithRandomNumberGenerator { WithRandomNumberGenerator() }
}

public struct UUIDGenerator: Sendable {
  public func callAsFunction() -> UUID { UUID() }
}
public struct WithRandomNumberGenerator: Sendable {
  public func callAsFunction<R>(_ work: (inout SystemRandomNumberGenerator) -> R) -> R {
    var generator = SystemRandomNumberGenerator()
    return work(&generator)
  }
}

public func prepareDependencies(_ change: (inout DependencyValues) -> Void) { change(&DependencyValues.current) }

@propertyWrapper
public struct Dependency<Value>: @unchecked Sendable {      // safe: a key path to a value that is Sendable
  private let path: KeyPath<DependencyValues, Value>
  public init(_ path: KeyPath<DependencyValues, Value>) { self.path = path }
  public var wrappedValue: Value { DependencyValues.current[keyPath: path] }
}

// MARK: - Problems

public let isTesting = false

public func reportIssue(_ message: String) { print("Issue: \(message)") }
public func reportIssue(_ error: any Error) { print("Issue: \(error)") }
@discardableResult
public func withErrorReporting<R>(_ work: () throws -> R) -> R? {
  do { return try work() } catch {
    reportIssue(error)
    return nil
  }
}
