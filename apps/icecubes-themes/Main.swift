// Opens IceCubes' theme picker as an app of its own. In IceCubes it is a page of Settings.
import SwiftUI

@main
struct IceCubesThemes: App {
  var body: some Scene {
    WindowGroup {
      NavigationStack {
        ThemePreviewView()
          .navigationBarTitleDisplayMode(.inline)
      }
      .environment(Theme.shared)
    }
  }
}
