// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "ComposeBuildClaimKit",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .tvOS(.v16),
        .watchOS(.v9)
    ],
    products: [
        .library(name: "ComposeBuildClaimKit", targets: ["ComposeBuildClaimKit"]),
        .executable(name: "ComposeBuildClaimDemo", targets: ["ComposeBuildClaimDemo"])
    ],
    targets: [
        .target(name: "ComposeBuildClaimKit"),
        .executableTarget(name: "ComposeBuildClaimDemo", dependencies: ["ComposeBuildClaimKit"]),
        .testTarget(name: "ComposeBuildClaimKitTests", dependencies: ["ComposeBuildClaimKit"],
                    resources: [.copy("Blind"), .copy("Oracle")])
    ],
    swiftLanguageModes: [.v6]
)
