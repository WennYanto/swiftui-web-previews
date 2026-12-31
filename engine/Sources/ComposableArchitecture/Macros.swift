// engine/Macros has the code behind these.

@attached(member, names: named(State), named(Action), named(CaseScope), named(reduceCase), named(scope), named(Body), named(reduce))
@attached(memberAttribute)
@attached(extension, conformances: Reducer, CaseReducer)
public macro Reducer() = #externalMacro(module: "EngineMacros", type: "ReducerMacro")

@attached(member, names: named(AllCasePaths), named(allCasePaths))
@attached(extension, conformances: CasePathable)
public macro CasePathable() = #externalMacro(module: "EngineMacros", type: "CasePathableMacro")

@attached(member, names: named(init))
public macro DependencyClient() = #externalMacro(module: "EngineMacros", type: "DependencyClientMacro")

@attached(peer)
public macro ObservableState() = #externalMacro(module: "EngineMacros", type: "ObservableStateMacro")
