// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "TallyEngine",
    platforms: [.macOS(.v14)],
    products: [.library(name: "TallyEngine", targets: ["TallyEngine"])],
    targets: [
        .target(name: "TallyEngine", path: "TallyEngine/Sources"),
        .testTarget(name: "TallyEngineTests", dependencies: ["TallyEngine"], path: "Tests"),
    ]
)
