@_exported import FoundationEssentials
@_exported import Observation

@MainActor @preconcurrency
public protocol View {
  associatedtype Body: View
  @ViewBuilder var body: Body { get }
}

extension Never: View {
  public var body: Never { fatalError() }
}

/// A view that makes nodes itself, instead of describing other views in its `body`.
@MainActor
protocol Primitive: View where Body == Never {
  func makeNodes(_ context: Context) -> [Node]
}

extension Primitive {
  public var body: Never { fatalError("\(Self.self) has no body") }
}

/// What a view inherits from the views around it.
@MainActor
public struct Context {
  /// Where the view is in the tree. It stays the same from one update to the next, so state is kept by it.
  var path: String
  var environment = EnvironmentValues()
  /// The navigation bar that shows this view's title, and the pages it can open.
  var bar: NavigationBar?
  var navigator: Navigator?

  func child(_ name: String) -> Context {
    var copy = self
    copy.path += "/" + name
    return copy
  }

  /// For views inside a stack: they are part of a form row, not a row themselves.
  func inside(_ name: String) -> Context {
    var copy = child(name)
    copy.environment.form.isRow = false
    return copy
  }
}

/// Turns a view into nodes, by asking for its `body` until only primitive views are left.
@MainActor
func resolve<V: View>(_ view: V, _ context: Context) -> [Node] {
  if let primitive = view as? any Primitive { return primitive.makeNodes(context) }
  connectProperties(of: view, context)
  return resolve(view.body, context.child("body"))
}

/// Resolves a view that is used as one box. Several views overlap, as in a ZStack.
@MainActor
func resolveOne<V: View>(_ view: V, _ context: Context, alignment: Alignment = .center) -> Node {
  let nodes = resolve(view, context)
  return nodes.count == 1 ? nodes[0] : OverlapNode(context.path + "#", alignment: alignment, children: nodes)
}

// MARK: - Building views

@MainActor
@resultBuilder
public enum ViewBuilder {
  public static func buildExpression<V: View>(_ view: V) -> V { view }
  public static func buildBlock() -> EmptyView { EmptyView() }
  public static func buildBlock<V: View>(_ view: V) -> V { view }
  public static func buildBlock<each V: View>(_ views: repeat each V) -> TupleView<(repeat each V)> {
    TupleView((repeat each views)) { context in
      var nodes: [Node] = []
      var index = 0
      for view in repeat each views {
        nodes += resolve(view, context.child("\(index)"))
        index += 1
      }
      return nodes
    }
  }
  public static func buildIf<V: View>(_ view: V?) -> V? { view }
  public static func buildEither<A: View, B: View>(first: A) -> _ConditionalContent<A, B> { .first(first) }
  public static func buildEither<A: View, B: View>(second: B) -> _ConditionalContent<A, B> { .second(second) }
  public static func buildLimitedAvailability<V: View>(_ view: V) -> AnyView { AnyView(view) }
}

public struct EmptyView: View, Primitive {
  public init() {}
  func makeNodes(_ context: Context) -> [Node] { [] }
}

public struct TupleView<T>: View, Primitive {
  public let value: T
  private let make: @MainActor (Context) -> [Node]

  init(_ value: T, make: @escaping @MainActor (Context) -> [Node]) {
    (self.value, self.make) = (value, make)
  }
  func makeNodes(_ context: Context) -> [Node] { make(context) }
}

public enum _ConditionalContent<A: View, B: View>: View, Primitive {
  case first(A), second(B)

  func makeNodes(_ context: Context) -> [Node] {
    switch self {
    case .first(let view): resolve(view, context.child("if"))
    case .second(let view): resolve(view, context.child("else"))
    }
  }
}

extension Optional: View where Wrapped: View {
  public typealias Body = Never
}
extension Optional: Primitive where Wrapped: View {
  func makeNodes(_ context: Context) -> [Node] { map { resolve($0, context.child("some")) } ?? [] }
}

public struct AnyView: View, Primitive {
  private let make: @MainActor (Context) -> [Node]
  public init<V: View>(_ view: V) { make = { resolve(view, $0.child("\(V.self)")) } }
  func makeNodes(_ context: Context) -> [Node] { make(context) }
}

public struct Group<Content: View>: View, Primitive {
  private let content: Content
  public init(@ViewBuilder content: () -> Content) { self.content = content() }
  func makeNodes(_ context: Context) -> [Node] { resolve(content, context.child("group")) }
}

public struct ForEach<Data: RandomAccessCollection, ID: Hashable, Content: View>: View, Primitive {
  private let data: Data
  private let id: (Data.Element) -> ID
  private let content: (Data.Element) -> Content

  public init(_ data: Data, @ViewBuilder content: @escaping (Data.Element) -> Content)
  where Data.Element: Identifiable, ID == Data.Element.ID {
    (self.data, self.id, self.content) = (data, { $0.id }, content)
  }
  public init(_ data: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder content: @escaping (Data.Element) -> Content) {
    (self.data, self.id, self.content) = (data, { $0[keyPath: id] }, content)
  }
  public init(_ data: Data, @ViewBuilder content: @escaping (Data.Element) -> Content)
  where Data == Range<Int>, ID == Int {
    (self.data, self.id, self.content) = (data, { $0 }, content)
  }

  func makeNodes(_ context: Context) -> [Node] {
    data.flatMap { resolve(content($0), context.child("[\(id($0))]")) }
  }
}

// MARK: - Modifiers

@MainActor @preconcurrency
public protocol ViewModifier {
  associatedtype Body: View
  typealias Content = _ViewModifier_Content<Self>
  @ViewBuilder func body(content: Content) -> Body
}

public struct _ViewModifier_Content<Modifier: ViewModifier>: View, Primitive {
  let make: @MainActor (Context) -> [Node]
  func makeNodes(_ context: Context) -> [Node] { make(context) }
}

public struct ModifiedContent<Content: View, Modifier: ViewModifier>: View, Primitive {
  let content: Content
  let modifier: Modifier

  func makeNodes(_ context: Context) -> [Node] {
    connectProperties(of: modifier, context)
    let content = content
    return resolve(modifier.body(content: .init { resolve(content, $0.child("content")) }), context.child("modifier"))
  }
}

/// A modifier of our own: it can change what the content inherits, and wrap each of its nodes.
struct Modified<Content: View>: View, Primitive {
  let content: Content
  var change: @MainActor (inout Context) -> Void = { _ in }
  var wrap: @MainActor (Node, Context) -> Node = { node, _ in node }

  func makeNodes(_ context: Context) -> [Node] {
    var inner = context.child("m")
    change(&inner)
    let nodes = resolve(content, inner)
    return nodes.enumerated().map { index, node in
      wrap(node, nodes.count == 1 ? context : context.child("\(index)"))
    }
  }
}

extension View {
  public func modifier<M: ViewModifier>(_ modifier: M) -> ModifiedContent<Self, M> {
    ModifiedContent(content: self, modifier: modifier)
  }
  func wrapped(_ wrap: @escaping @MainActor (Node, Context) -> Node) -> Modified<Self> {
    Modified(content: self, wrap: wrap)
  }
  func inheriting(_ change: @escaping @MainActor (inout Context) -> Void) -> Modified<Self> {
    Modified(content: self, change: change)
  }
}
