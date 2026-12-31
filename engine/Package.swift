// swift-tools-version: 6.2
// Our own SwiftUI for the browser. It uses the Swift toolchain and nothing else.
import PackageDescription

let package = Package(
  name: "Engine",
  products: [
    .library(name: "SwiftUI", targets: ["SwiftUI"]),
    .library(name: "Combine", targets: ["Combine"]),
  ],
  targets: [
    .target(name: "CHost"),      // the functions the web page gives to Swift
    .target(name: "SwiftUI", dependencies: ["CHost"]),
    .target(name: "Combine"),    // so that `import Combine` compiles
  ]
)
