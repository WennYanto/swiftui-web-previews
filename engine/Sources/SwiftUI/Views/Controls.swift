/// A button's nodes. In a form, the whole row becomes the button.
@MainActor
func makeButton<Label: View>(
  _ label: Label, _ context: Context, opensPage: Bool = false, _ action: @escaping @MainActor () -> Void
) -> [Node] {
  let node = resolveOne(label, context.inside("label"))
  let action = context.environment.isEnabled ? action : nil
  guard context.environment.form.isRow else { return [EffectNode(context.path, node, action: action)] }
  let row = WrapperNode(context.path, node)
  row.traits.rowAction = action
  row.traits.opensPage = opensPage
  return [row]
}

public struct Button<Label: View>: View, Primitive {
  private let action: @MainActor () -> Void
  private let label: Label

  public init(action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> Label) {
    (self.action, self.label) = (action, label())
  }
  public init(_ title: LocalizedStringKey, action: @escaping @MainActor () -> Void) where Label == Text {
    (self.action, self.label) = (action, Text(title))
  }

  func makeNodes(_ context: Context) -> [Node] {
    var context = context
    context.environment.foreground = context.environment.isEnabled ? context.environment.tint ?? .accentColor : .tertiary
    return makeButton(label, context, action)
  }
}

public struct Label<Title: View, Icon: View>: View, Primitive {
  private let title: Title
  private let icon: Icon

  public init(@ViewBuilder title: () -> Title, @ViewBuilder icon: () -> Icon) { (self.title, self.icon) = (title(), icon()) }
  public init(_ title: LocalizedStringKey, systemImage: String) where Title == Text, Icon == Image {
    (self.title, self.icon) = (Text(title), Image(systemName: systemImage))
  }

  func makeNodes(_ context: Context) -> [Node] {
    let isForm = context.environment.form.isForm
    var iconContext = context.inside("icon")
    if isForm {
      iconContext.environment.foreground = context.environment.foreground ?? context.environment.tint ?? .accentColor
      iconContext.environment.font = .title3      // larger than the text beside it
    }
    let icon = resolveOne(icon, iconContext)
    let title = resolveOne(title, context.inside("title"))
    // Forms line up the titles of all rows, whatever the width of their icons.
    let column = FrameNode(context.path + "/column", icon, width: .init(least: 24, ideal: 24, most: 24), height: .init(), alignment: .center)
    let row = StackNode(context.path, axis: .horizontal, alignment: 0.5, spacing: isForm ? 16 : 8, children: [isForm ? column : icon, title])
    if isForm { row.traits.separatorInset = 40 }
    return [row]
  }
}

// MARK: - Toggle

public struct Toggle<Label: View>: View {
  @Binding private var isOn: Bool
  private let label: Label

  public init(isOn: Binding<Bool>, @ViewBuilder label: () -> Label) {
    (self._isOn, self.label) = (isOn, label())
  }
  public init(_ title: LocalizedStringKey, isOn: Binding<Bool>) where Label == Text {
    self.init(isOn: isOn) { Text(title) }
  }

  public var body: some View {
    HStack {
      label
      Spacer()
      Switch(isOn: $isOn, label: label)
    }
  }
}

private struct Switch<Label: View>: View, Primitive {
  let isOn: Binding<Bool>
  let label: Label

  func makeNodes(_ context: Context) -> [Node] {
    let name = resolve(label, context.child("name")).map(\.spokenText).joined(separator: " ")
    return [SwitchNode(context.path, isOn: isOn, name: name, context.environment)]
  }
}

private final class SwitchNode: Node {
  /// Read when the node is made, while the runtime notes what the view depends on.
  private let value: Bool
  private let isOn: Binding<Bool>
  private let name: String
  private let environment: EnvironmentValues

  init(_ id: String, isOn: Binding<Bool>, name: String, _ environment: EnvironmentValues) {
    (self.value, self.isOn, self.name, self.environment) = (isOn.wrappedValue, isOn, name, environment)
    super.init(id)
  }

  override func measure(_ proposal: Proposal) -> CGSize { CGSize(width: 61, height: 28) }

  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: Canvas) {
    let isOn = isOn
    let flip: @MainActor () -> Void = { isOn.wrappedValue.toggle() }
    let action = environment.isEnabled ? flip : nil
    let track = CGRect(x: origin.x, y: origin.y, width: 63, height: 28)    // reaches 2 points into the margin, as on iOS 26
    let color = (value ? environment.tint ?? .green : .tertiary).css(in: environment)
    canvas.add(
      .box, id, track,
      css: "border-radius:14px;background:\(color);transition:background .25s" + (environment.isEnabled ? "" : ";opacity:.5"),
      attributes: "role=switch\u{1D}aria-checked=\(value)\u{1D}aria-label=\(name)",
      action: action,
      content: {
        canvas.add(.box, id + "/knob", CGRect(x: track.minX + (value ? 24 : 2), y: track.minY + 2, width: 37, height: 24),
                   css: "border-radius:12px;background:#fff;transition:left .25s cubic-bezier(.3,1.3,.6,1)")
      }
    )
  }
}

// MARK: - Picker

public struct Picker<Label: View, Value: Hashable, Content: View>: View, Primitive {
  private let selection: Binding<Value>
  private let label: Label
  private let content: Content

  public init(selection: Binding<Value>, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
    (self.selection, self.label, self.content) = (selection, label(), content())
  }
  public init(selection: Binding<Value>, label: Label, @ViewBuilder content: () -> Content) {
    (self.selection, self.label, self.content) = (selection, label, content())
  }
  public init(_ title: LocalizedStringKey, selection: Binding<Value>, @ViewBuilder content: () -> Content) where Label == Text {
    self.init(selection: selection, label: Text(title), content: content)
  }

  /// The choices, in the groups that sections make.
  private func groups(_ context: Context) -> [[Node]] {
    var groups: [[Node]] = [[]]
    for node in resolve(content, context) {
      if let section = node as? SectionNode { groups += [section.rows, []] } else { groups[groups.count - 1].append(node) }
    }
    return groups.filter { !$0.isEmpty }
  }

  func makeNodes(_ context: Context) -> [Node] {
    let environment = context.environment
    let selected = AnyHashable(selection.wrappedValue)

    var valueContext = context.inside("value")
    let color = environment.isEnabled ? environment.tint ?? .secondary : .tertiary
    valueContext.environment.foreground = color
    let value = groups(valueContext).joined().first { $0.traits.tag == selected }
    let arrows = ArrowsNode(context.path + "/arrows", css: "stroke:\(color.css(in: environment))")
    let button = StackNode(context.path + "/value", axis: .horizontal, alignment: 0.5, spacing: 5, children: [value, arrows].compactMap(\.self))

    let runtime = Runtime.shared
    let path = context.path
    let anchor = MenuNode(path + "/menu", button)
    if runtime.openMenu == path {
      var menuContext = context.inside("items")
      menuContext.environment.form = FormStyle()
      menuContext.environment.foreground = nil
      let selection = selection
      anchor.menu = .init(groups: groups(menuContext), selected: selected, environment: environment) { tag in
        runtime.openMenu = nil
        if let value = tag?.base as? Value { selection.wrappedValue = value }
      }
    }

    let openMenu: @MainActor () -> Void = { runtime.openMenu = path }
    let open = environment.isEnabled ? openMenu : nil
    let row = StackNode(path, axis: .horizontal, alignment: 0.5, spacing: nil, children: [
      resolveOne(label, context.inside("label")), SpacerNode(path + "/spacer", least: 8), anchor,
    ])
    guard environment.form.isRow else { return [EffectNode(path + "/button", row, attributes: "aria-haspopup=menu", action: open)] }
    row.traits.rowAction = open
    return [row]
  }
}

extension View {
  public func tag<V: Hashable>(_ tag: V) -> some View {
    wrapped {
      let node = WrapperNode($1.path, $0)
      node.traits.tag = AnyHashable(tag)
      return node
    }
  }
}

/// The two small arrows beside a picker's value.
private final class ArrowsNode: Node {
  private let css: String
  init(_ id: String, css: String) {
    self.css = css
    super.init(id)
  }
  override func measure(_ proposal: Proposal) -> CGSize { CGSize(width: 12, height: 13) }
  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: Canvas) {
    canvas.add(.path, id, CGRect(x: origin.x + 1.2, y: origin.y, width: 9, height: 13),
               css: "fill:none;\(css);stroke-width:1.6;stroke-linecap:round;stroke-linejoin:round", text: "M1 4.4L4.5 1L8 4.4M1 8.6L4.5 12L8 8.6")
  }
}

/// A picker's value, and the menu that opens beside it. The look is close to iOS 26's, without its glass.
private final class MenuNode: WrapperNode {
  struct Menu {
    let groups: [[Node]]
    let selected: AnyHashable
    let environment: EnvironmentValues
    /// Called with the tag of the chosen item, or `nil` for a tap elsewhere.
    let choose: @MainActor (AnyHashable?) -> Void
  }

  private static let width = 250.0
  private static let itemHeight = 44.0
  private static let textStart = 46.0

  var menu: Menu?

  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: Canvas) {
    canvas.add(.box, id, CGRect(origin: origin, size: size(proposal)), content: { child.place(at: origin, proposal, on: canvas) })
    if let menu { canvas.overlay = { self.draw(menu, on: canvas) } }
  }

  private func draw(_ menu: Menu, on canvas: Canvas) {
    canvas.add(.box, id + "/outside", canvas.screen, attributes: "data-dismiss=1\u{1D}aria-label=Close menu", action: { menu.choose(nil) })

    let offer = Proposal(Self.width - Self.textStart - 16, nil)
    let heights = menu.groups.map { $0.map { max(Self.itemHeight, $0.size(offer).height + 22) } }
    let gap = 17.0, edge = 10.0
    let height = heights.joined().reduce(0, +) + gap * Double(menu.groups.count - 1) + 2 * edge
    // The page moves it beside the button.
    let frame = CGRect(x: 0, y: 0, width: Self.width, height: min(height, canvas.safeArea.height))
    let css = "overflow-y:auto;border-radius:30px;background:\(Color.menu.css(in: menu.environment));box-shadow:0 8px 40px rgba(0,0,0,.22)"
    canvas.add(.box, id + "/items", frame, css: css, attributes: "role=menu\u{1D}data-anchor=\(id)", content: {
      var y = edge
      for (group, items) in menu.groups.enumerated() {
        if group > 0 {
          canvas.add(.box, id + "/line\(group)", CGRect(x: 24, y: y + 8, width: Self.width - 48, height: 1),
                     css: "background:\(Color.separator.css(in: menu.environment))")
          y += gap
        }
        for (item, height) in zip(items, heights[group]) {
          draw(item, in: CGRect(x: 0, y: y, width: Self.width, height: height), offer, menu, on: canvas)
          y += height
        }
      }
    })
  }

  private func draw(_ item: Node, in frame: CGRect, _ offer: Proposal, _ menu: Menu, on canvas: Canvas) {
    let isSelected = item.traits.tag == menu.selected
    let color = Color.primary.css(in: menu.environment)
    canvas.add(.box, item.id + "/item", frame, attributes: "role=menuitemradio\u{1D}aria-checked=\(isSelected)", action: { menu.choose(item.traits.tag) }, content: {
      if isSelected {
        canvas.add(.path, item.id + "/check", CGRect(x: 21, y: frame.midY - 6.5, width: 14, height: 13),
                   css: "fill:none;stroke:\(color);stroke-width:2;stroke-linecap:round;stroke-linejoin:round", text: "M1.5 7.5L5 11.5L12.5 1.5")
      }
      item.place(at: CGPoint(x: Self.textStart, y: frame.midY - item.size(offer).height / 2), offer, on: canvas)
    })
  }
}
