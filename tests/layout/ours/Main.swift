// Shows the layouts with our engine. tests/layout/run.mjs reads the probes from the boxes it sends.
import SwiftUI

extension View {
  func probe(_ name: String) -> some View { accessibilityLabel(LocalizedStringKey(name)) }
}

@main struct Main: App {
  var body: some Scene { WindowGroup { Cases() } }
}
