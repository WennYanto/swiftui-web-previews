/// How to put a value into a case of an enum, and how to get it out again.
public struct AnyCasePath<Root, Value>: Sendable {
  public let embed: @Sendable (Value) -> Root
  public let extract: @Sendable (Root) -> Value?
  public init(embed: @escaping @Sendable (Value) -> Root, extract: @escaping @Sendable (Root) -> Value?) {
    (self.embed, self.extract) = (embed, extract)
  }
}

public protocol CasePathable {
  associatedtype AllCasePaths
  static var allCasePaths: AllCasePaths { get }
}

/// Lets a key path go through the cases of enums, as in `\.screen.presented`.
@dynamicMemberLookup
public struct Case<Value> {
  /// From the enum where the path starts to the value where it is now.
  let embed: (Value) -> Any
  let extract: (Any) -> Value?

  public subscript<Next>(dynamicMember next: KeyPath<Value.AllCasePaths, AnyCasePath<Value, Next>>) -> Case<Next>
  where Value: CasePathable {
    let step = Value.allCasePaths[keyPath: next]
    return Case<Next>(embed: { embed(step.embed($0)) }, extract: { extract($0).flatMap(step.extract) })
  }
}

public typealias CaseKeyPath<Root, Value> = KeyPath<Case<Root>, Case<Value>>

/// A case key path in a form that is quick to use.
struct CasePath<Root, Value>: @unchecked Sendable {      // safe: it only calls the enum's own functions
  private let path: Case<Value>
  init(_ keyPath: CaseKeyPath<Root, Value>) {
    path = Case<Root>(embed: { $0 }, extract: { $0 as? Root })[keyPath: keyPath]
  }
  func embed(_ value: Value) -> Root { path.embed(value) as! Root }
  func extract(_ root: Root) -> Value? { path.extract(root) }
}

extension CasePathable {
  /// Changes the value of one case, when the enum has that case now.
  public mutating func modify<Value>(_ path: CaseKeyPath<Self, Value>, yield change: (inout Value) -> Void) {
    let path = CasePath(path)
    guard var value = path.extract(self) else { return reportIssue("This enum has another case now.") }
    change(&value)
    self = path.embed(value)
  }
}
