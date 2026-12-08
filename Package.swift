// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "SketchCore", products: [.library(name: "SketchCore", targets: ["SketchCore"])], targets: [.target(name: "SketchCore", path: "ios/GEDRLiDARSketch/Core"), .testTarget(name: "SketchCoreTests", dependencies: ["SketchCore"], path: "Tests")])
