// A first page that opens four of IceCubes' settings pages, which are the original ones.
// IceCubes' own first page also needs accounts, a database and the network.
import DesignSystem
import Env
import SwiftUI

@main
struct IceCubesSettings: App {
  var body: some Scene {
    WindowGroup {
      SettingsPage()
        .environment(Theme.shared)
        .environment(UserPreferences.shared)
    }
  }
}

struct SettingsPage: View {
  @Environment(Theme.self) private var theme

  var body: some View {
    NavigationStack {
      Form {
        Section("settings.section.general") {
          NavigationLink(destination: ThemePreviewView()) {
            Label("design.theme.navigation-title", systemImage: "paintpalette")
          }
          NavigationLink(destination: HapticSettingsView()) {
            Label("settings.general.haptic", systemImage: "waveform.path")
          }
          NavigationLink(destination: ContentSettingsView()) {
            Label("settings.general.content", systemImage: "rectangle.stack")
          }
          NavigationLink(destination: SwipeActionsSettingsView()) {
            Label("settings.general.swipeactions", systemImage: "hand.draw")
          }
        }
        .listRowBackground(theme.primaryBackgroundColor)
      }
      .scrollContentBackground(.hidden)
      .background(theme.secondaryBackgroundColor)
      .navigationTitle("settings.title")
      .navigationBarTitleDisplayMode(.inline)
    }
    .tint(theme.tintColor)
  }
}
