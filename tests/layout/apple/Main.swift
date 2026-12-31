// Prints where Apple's SwiftUI puts each probe. See tests/test_layout.py.
import AppKit
import SwiftUI

extension View {
  func probe(_ name: String) -> some View {
    background(GeometryReader { report(name, $0.frame(in: .named("cases"))) })
  }
}

@MainActor var frames: [String: Set<[CGFloat]>] = [:]

@MainActor func report(_ name: String, _ frame: CGRect) -> Color {
  frames[name, default: []].insert([frame.minX, frame.minY, frame.width, frame.height])
  return .clear
}

@main struct Main {
  @MainActor static func main() throws {
    _ = NSApplication.shared
    let view = NSHostingView(rootView: Cases().coordinateSpace(name: "cases"))
    let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 800), styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = view
    view.layoutSubtreeIfNeeded()
    view.displayIfNeeded()
    let sorted = frames.mapValues { $0.sorted { $0.lexicographicallyPrecedes($1) } }
    print(String(decoding: try JSONEncoder().encode(sorted), as: UTF8.self))
  }
}
