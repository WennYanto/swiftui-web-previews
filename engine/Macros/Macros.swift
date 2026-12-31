// The macros of our ComposableArchitecture module. They run in the compiler, on the Mac.
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

struct MacroError: Error, CustomStringConvertible {
  let description: String
}

private struct Case {
  let name: String
  let types: [String]
  let labels: [String?]

  /// One value is itself, several are a tuple, and none is `Void`.
  var value: String { types.count == 1 ? types[0] : "(" + types.joined(separator: ", ") + ")" }
}

private func findCases(_ declaration: some DeclGroupSyntax) -> [Case] {
  declaration.memberBlock.members.compactMap { $0.decl.as(EnumCaseDeclSyntax.self) }.flatMap(\.elements).map { element in
    let parameters = element.parameterClause.map { Array($0.parameters) } ?? []
    return Case(name: element.name.text, types: parameters.map(\.type.trimmedDescription), labels: parameters.map { $0.firstName?.text })
  }
}

/// `@Reducer`: conforms a struct to `Reducer`. For an enum of screens it also writes the state, the actions and the body.
public struct ReducerMacro: MemberMacro, MemberAttributeMacro, ExtensionMacro {
  public static func expansion(
    of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax, providingExtensionsOf type: some TypeSyntaxProtocol,
    conformingTo protocols: [TypeSyntax], in context: some MacroExpansionContext
  ) throws -> [ExtensionDeclSyntax] {
    let kind = declaration.is(EnumDeclSyntax.self) ? "CaseReducer, ComposableArchitecture.Reducer" : "Reducer"
    return [try ExtensionDeclSyntax("extension \(type.trimmed): ComposableArchitecture.\(raw: kind) {}")]
  }

  public static func expansion(
    of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax, providingAttributesFor member: some DeclSyntaxProtocol,
    in context: some MacroExpansionContext
  ) throws -> [AttributeSyntax] {
    if let action = member.as(EnumDeclSyntax.self), action.name.text == "Action", !"\(action.attributes)".contains("CasePathable") {
      return ["@CasePathable"]
    }
    if let body = member.as(VariableDeclSyntax.self), body.bindings.first?.pattern.trimmedDescription == "body", body.attributes.isEmpty {
      return ["@ComposableArchitecture.ReducerBuilder<Self.State, Self.Action>"]
    }
    return []
  }

  public static func expansion(
    of node: AttributeSyntax, providingMembersOf declaration: some DeclGroupSyntax, conformingTo protocols: [TypeSyntax],
    in context: some MacroExpansionContext
  ) throws -> [DeclSyntax] {
    guard let screens = declaration.as(EnumDeclSyntax.self) else { return [] }
    let cases = findCases(screens)
    guard cases.allSatisfy({ $0.types.count == 1 }) else { throw MacroError(description: "Each case needs one reducer.") }
    func each(_ line: (Case) -> String) -> String { cases.map(line).joined(separator: "\n") }

    return [
      """
      @CasePathable enum State: ComposableArchitecture.CaseReducerState {
        typealias StateReducer = \(raw: screens.name.text)
        \(raw: each { "case \($0.name)(\($0.types[0]).State)" })
        static func reduceCase(into state: inout State, action: Action) -> ComposableArchitecture.Effect<Action> {
          \(raw: screens.name.text).reduceCase(into: &state, action: action)
        }
        var caseName: String {
          switch self {
          \(raw: each { "case .\($0.name): \"\($0.name)\"" })
          }
        }
      }
      """,
      """
      @CasePathable enum Action {
        \(raw: each { "case \($0.name)(\($0.types[0]).Action)" })
      }
      """,
      """
      @MainActor enum CaseScope {
        \(raw: each { "case \($0.name)(ComposableArchitecture.StoreOf<\($0.types[0])>)" })
      }
      """,
      """
      static func reduceCase(into state: inout State, action: Action) -> ComposableArchitecture.Effect<Action> {
        switch (state, action) {
        \(raw: each {
          """
          case (.\($0.name)(var child), .\($0.name)(let action)):
            let effect = \($0.types[0])().reduce(into: &child, action: action)
            state = .\($0.name)(child)
            return effect.map { .\($0.name)($0) }
          """
        })
        default: return .none
        }
      }
      """,
      """
      @MainActor static func scope(_ store: ComposableArchitecture.Store<State, Action>) -> CaseScope {
        switch store.state {
        \(raw: each {
          """
          case .\($0.name)(let last):
            return .\($0.name)(store.scope(last: last, state: { if case .\($0.name)(let child) = $0 { child } else { nil } }, action: { .\($0.name)($0) }))
          """
        })
        }
      }
      """,
      """
      func reduce(into state: inout State, action: Action) -> ComposableArchitecture.Effect<Action> {
        Self.reduceCase(into: &state, action: action)
      }
      """,
      "typealias Body = Never",
    ]
  }
}

/// `@CasePathable`: a key path for every case of an enum.
public struct CasePathableMacro: MemberMacro, ExtensionMacro {
  public static func expansion(
    of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax, providingExtensionsOf type: some TypeSyntaxProtocol,
    conformingTo protocols: [TypeSyntax], in context: some MacroExpansionContext
  ) throws -> [ExtensionDeclSyntax] {
    [try ExtensionDeclSyntax("extension \(type.trimmed): ComposableArchitecture.CasePathable {}")]
  }

  public static func expansion(
    of node: AttributeSyntax, providingMembersOf declaration: some DeclGroupSyntax, conformingTo protocols: [TypeSyntax],
    in context: some MacroExpansionContext
  ) throws -> [DeclSyntax] {
    guard let root = declaration.as(EnumDeclSyntax.self)?.name.text else { throw MacroError(description: "@CasePathable needs an enum.") }
    let paths = findCases(declaration).map { item in
      let names = item.types.indices.map { "value\($0)" }
      let embedded = zip(item.labels, item.types.indices).map { label, index in
        (label.map { "\($0): " } ?? "") + (item.types.count == 1 ? "$0" : "$0.\(index)")
      }
      let embed = names.isEmpty ? "{ _ in .\(item.name) }" : "{ .\(item.name)(\(embedded.joined(separator: ", "))) }"
      let pattern = names.isEmpty ? ".\(item.name)" : ".\(item.name)(\(names.map { "let \($0)" }.joined(separator: ", ")))"
      return """
        var \(item.name): ComposableArchitecture.AnyCasePath<\(root), \(item.value)> {
          .init(embed: \(embed), extract: { if case \(pattern) = $0 { (\(names.joined(separator: ", "))) } else { nil } })
        }
        """
    }
    return [
      "struct AllCasePaths: Sendable {\n\(raw: paths.joined(separator: "\n"))\n}",
      "static var allCasePaths: AllCasePaths { AllCasePaths() }",
    ]
  }
}

/// `@DependencyClient`: an initializer in which every closure has a default that does nothing.
public struct DependencyClientMacro: MemberMacro {
  public static func expansion(
    of node: AttributeSyntax, providingMembersOf declaration: some DeclGroupSyntax, conformingTo protocols: [TypeSyntax],
    in context: some MacroExpansionContext
  ) throws -> [DeclSyntax] {
    var parameters: [String] = [], lines: [String] = []
    for binding in declaration.memberBlock.members.compactMap({ $0.decl.as(VariableDeclSyntax.self) }).flatMap(\.bindings) {
      let name = binding.pattern.trimmedDescription
      guard let type = binding.typeAnnotation?.type, let function = type.as(AttributedTypeSyntax.self)?.baseType.as(FunctionTypeSyntax.self)
              ?? type.as(FunctionTypeSyntax.self) else { continue }
      let ignored = function.parameters.map { _ in "_" }.joined(separator: ", ")
      let initial = binding.initializer?.value.trimmedDescription ?? (ignored.isEmpty ? "{}" : "{ \(ignored) in }")
      parameters.append("\(name): @escaping \(type.trimmedDescription) = \(initial)")
      lines.append("self.\(name) = \(name)")
    }
    return ["init(\(raw: parameters.joined(separator: ", "))) {\n\(raw: lines.joined(separator: "\n"))\n}"]
  }
}

/// `@ObservableState` needs no code: our stores notice every change of their state.
public struct ObservableStateMacro: PeerMacro {
  public static func expansion(
    of node: AttributeSyntax, providingPeersOf declaration: some DeclSyntaxProtocol, in context: some MacroExpansionContext
  ) throws -> [DeclSyntax] { [] }
}
