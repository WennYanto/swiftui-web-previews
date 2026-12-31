// swift-tools-version: 6.2
// Our own SwiftUI for the browser. It uses the Swift toolchain and nothing else.
import PackageDescription

let package = Package(
  name: "Engine",
  products: [
    .library(name: "SwiftUI", targets: ["SwiftUI"]),
    .library(name: "UIKit", targets: ["UIKit"]),
    .library(name: "SmallFoundation", targets: ["SmallFoundation"]),
    .library(name: "Combine", targets: ["Combine"]),
    .library(name: "RealityKit", targets: ["RealityKit"]),
    .library(name: "Metal", targets: ["Metal"]),
    .library(name: "AVFoundation", targets: ["AVFoundation"]),
    .library(name: "ComposableArchitecture", targets: ["ComposableArchitecture"]),
  ],
  targets: [
    .target(name: "CHost"),      // the functions the web page gives to Swift
    .target(name: "SwiftUI", dependencies: ["CHost", "SmallFoundation"]),
    .target(name: "SmallFoundation"),      // what `import Foundation` means here
    .target(name: "UIKit", dependencies: ["SwiftUI"]),
    .target(name: "Combine"),    // so that `import Combine` compiles
    .target(name: "Metal"),
    .target(name: "RealityKit", dependencies: ["CHost", "SwiftUI", "Metal"]),
    .target(name: "AVFoundation", dependencies: ["CHost", "SmallFoundation"]),
    // The Composable Architecture's interface, on top of our SwiftUI. Its macros are in Macros/.
    .target(name: "ComposableArchitecture", dependencies: ["SwiftUI"]),
  ]
)
