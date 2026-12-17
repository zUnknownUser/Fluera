// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Learning",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "LearningCore", targets: ["LearningCore"]),
        .library(name: "LearningData", targets: ["LearningData"])
    ],
    targets: [
        .target(name: "LearningCore"),
        .target(name: "LearningData", dependencies: ["LearningCore"]),
        .testTarget(
            name: "LearningDataTests",
            dependencies: ["LearningCore", "LearningData"]
        )
    ],
    swiftLanguageModes: [.v6]
)
