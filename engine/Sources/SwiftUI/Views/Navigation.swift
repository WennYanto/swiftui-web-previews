/// Collects the title that a page asks for.
@MainActor
final class NavigationBar {
  var title: String?
}

/// The pages of one NavigationStack. A page is known by the path of the link that opened it.
@MainActor
final class Navigator {
  fileprivate let open: StateBox<[String]>
  /// What each link on the pages opens, collected anew in every update.
  fileprivate var destinations: [String: @MainActor (Context) -> Node] = [:]

  fileprivate init(_ open: StateBox<[String]>) { self.open = open }

  func register(_ link: String, _ destination: @escaping @MainActor (Context) -> Node) { destinations[link] = destination }
  func push(_ link: String) {
    open.value.append(link)
    Runtime.shared.setNeedsUpdate()
  }
  func pop(to depth: Int) {
    open.value = Array(open.value.prefix(depth))
    Runtime.shared.setNeedsUpdate()
  }
}

public struct NavigationStack<Content: View>: View, Primitive {
  private let content: Content
  public init(@ViewBuilder root: () -> Content) { content = root() }

  func makeNodes(_ context: Context) -> [Node] {
    let navigator = Navigator(Runtime.shared.keepState(context.path + ".pages") { [] })
    var pages: [NavigationNode.Page] = []

    func add(_ name: String, _ make: (Context) -> Node) {
      let depth = pages.count
      var inner = context.child(name)
      inner.bar = NavigationBar()
      inner.navigator = navigator
      let goBack: @MainActor () -> Void = { navigator.pop(to: depth - 1) }
      let back = depth == 0 ? nil : goBack
      if let back { inner.environment.dismiss = DismissAction(action: back) }
      let content = make(inner)
      let title = inner.bar?.title.map {
        TextNode(inner.path + "/title", $0, .headline, color: Color.primary.css(in: context.environment), limit: 1)
      }
      pages.append(.init(id: inner.path, content: content, title: title, back: back))
    }

    add("nav") { resolveOne(content, $0) }
    // Pages below the top one are kept, as on iOS: they have state, and may stop offering the link.
    for link in navigator.open.value {
      guard let destination = navigator.destinations[link] else { break }
      add("page[\(link)]", destination)
    }
    navigator.open.value = Array(navigator.open.value.prefix(pages.count - 1))
    return [NavigationNode(context.path, pages, context.environment)]
  }
}

final class NavigationNode: Node {
  struct Page {
    let id: String
    let content: Node
    let title: TextNode?
    let back: (@MainActor () -> Void)?
  }

  /// Measured on iOS 26: title and back button are in the middle of the first 44 points.
  private static let barHeight = 54.0
  private static let titleHeight = 44.0

  private let pages: [Page]
  private let environment: EnvironmentValues

  init(_ id: String, _ pages: [Page], _ environment: EnvironmentValues) {
    (self.pages, self.environment) = (pages, environment)
    super.init(id)
  }

  override func measure(_ proposal: Proposal) -> CGSize {
    CGSize(width: proposal.width ?? 0, height: proposal.height ?? 0)
  }

  override func place(at origin: CGPoint, _ proposal: Proposal, on canvas: DrawingBoard) {
    let frame = CGRect(origin: origin, size: size(proposal))
    for (index, page) in pages.enumerated() {
      let isTop = index == pages.count - 1
      // A covered page moves aside a little and stays in place for the way back.
      let css = "overflow:hidden;background:\(Color.background.css(in: environment));transition:transform .35s,visibility .35s"
        + (isTop ? "" : ";transform:translateX(-30%);visibility:hidden")
      canvas.add(.box, page.id + "/page", canvas.extend(frame), css: css, attributes: "data-page=\(index)", content: {
        draw(page, in: frame, on: canvas)
      })
    }
  }

  private func draw(_ page: Page, in frame: CGRect, on canvas: DrawingBoard) {
    let outer = canvas.safeArea
    let height = page.title == nil && page.back == nil ? 0 : Self.barHeight
    let area = CGRect(x: frame.minX, y: frame.minY + height, width: frame.width, height: frame.height - height)
    canvas.safeArea = area
    let offer = Proposal(area.size)
    page.content.place(at: Alignment.center.place(page.content.size(offer), in: area), offer, on: canvas)
    canvas.safeArea = outer
    guard height > 0 else { return }

    // What scrolls under the bar fades out.
    let covered = CGRect(x: frame.minX, y: canvas.screen.minY, width: frame.width, height: area.minY - canvas.screen.minY)
    let mask = "linear-gradient(#000 80%,transparent)"
    canvas.add(.box, page.id + "/bar", covered,
               css: "pointer-events:none;backdrop-filter:blur(14px);-webkit-mask-image:\(mask);mask-image:\(mask)")
    let bar = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: Self.titleHeight)
    if let title = page.title {
      let titleOffer = Proposal(bar.width - (page.back == nil ? 32 : 152), nil)
      title.place(at: Alignment.center.place(title.size(titleOffer), in: bar), titleOffer, on: canvas)
    }
    if let back = page.back {
      let button = CGRect(x: bar.minX + 16, y: bar.minY, width: 44, height: 44)
      canvas.add(.box, page.id + "/back", button,
                 css: "border-radius:22px;background:\(Color.control.css(in: environment));backdrop-filter:blur(8px);box-shadow:0 4px 32px rgba(0,0,0,.09)",
                 attributes: "aria-label=Back", action: back, content: {
        canvas.add(.path, page.id + "/back/arrow", CGRect(x: button.minX + 15, y: button.minY + 12.5, width: 11, height: 19),
                   css: "fill:none;stroke:\(Color.primary.css(in: environment));stroke-width:2.3;stroke-linecap:round;stroke-linejoin:round",
                   text: "M9.8 1.2L1.4 9.5L9.8 17.8")
      })
    }
  }
}

public struct NavigationLink<Label: View, Destination: View>: View, Primitive {
  private let label: Label
  private let destination: Destination

  public init(destination: Destination, @ViewBuilder label: () -> Label) {
    (self.label, self.destination) = (label(), destination)
  }
  public init(@ViewBuilder destination: () -> Destination, @ViewBuilder label: () -> Label) {
    (self.label, self.destination) = (label(), destination())
  }
  public init(_ title: LocalizedStringKey, destination: Destination) where Label == Text {
    (self.label, self.destination) = (Text(title), destination)
  }

  func makeNodes(_ context: Context) -> [Node] {
    let link = context.path
    let destination = destination
    context.navigator?.register(link) { resolveOne(destination, $0) }
    let navigator = context.navigator
    return makeButton(label, context, opensPage: true) { navigator?.push(link) }
  }
}

public struct NavigationBarItem {
  public enum TitleDisplayMode: Sendable { case automatic, inline, large }
}

extension View {
  public func navigationTitle(_ title: LocalizedStringKey) -> some View { inheriting { $0.bar?.title = title.text } }
  @_disfavoredOverload
  public func navigationTitle<S: StringProtocol>(_ title: S) -> some View { inheriting { $0.bar?.title = String(title) } }
  /// Only `.inline` titles exist so far, so the other modes look the same.
  public func navigationBarTitleDisplayMode(_ mode: NavigationBarItem.TitleDisplayMode) -> some View { self }
}
