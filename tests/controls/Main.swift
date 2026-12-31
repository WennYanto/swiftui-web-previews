// Controls to operate from run.mjs.
import SwiftUI

@MainActor @Observable final class Model {
  var isOn = true
  var fruit = "apple"
}

@main struct Main: App {
  @State private var model = Model()

  var body: some Scene {
    WindowGroup {
      NavigationStack {
        Form {
          NavigationLink(destination: Page()) { Text("Open") }
          NavigationLink(destination: Game()) { Text("Play") }
          Toggle("Off limits", isOn: .constant(true)).disabled(true)
        }.navigationTitle("Home")
      }.environment(model)
    }
  }
}

struct Page: View {
  @Environment(Model.self) private var model
  @Environment(\.dismiss) private var dismiss
  @AppStorage("count") private var count = 0
  @State private var visits = 0

  var body: some View {
    @Bindable var model = model
    Form {
      Section("Things") {
        // Nothing else reads `isOn`: the switch itself has to notice the change.
        Toggle("Switch", isOn: $model.isOn)
        Picker("Fruit", selection: $model.fruit) {
          Section { Text("Apple").tag("apple") }
          Section { ForEach(["pear", "plum"], id: \.self) { Text($0).tag($0) } }
        }
        Button("Count \(count) \(visits)") { count += 1; visits += 1 }
        Button("Leave") { dismiss() }
      }
    }.navigationTitle("Page")
  }
}
