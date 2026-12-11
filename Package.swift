// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Tbaredge",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "TbaredgeCore", targets: ["TbaredgeCore"]),
        .executable(name: "mt-probe", targets: ["mt-probe"]),
        .executable(name: "edge-demo", targets: ["edge-demo"]),
        .executable(name: "haptic-probe", targets: ["haptic-probe"]),
        .executable(name: "Tbaredge", targets: ["Tbaredge"]),
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.7.0"),
    ],
    targets: [
        // C declarations + dlopen loader for the private MultitouchSupport framework.
        .target(name: "CMultitouch"),
        .target(name: "TbaredgeCore", dependencies: ["CMultitouch"]),
        // Phase 0: prints live trackpad contacts to tune edge zones and palm rejection.
        .executableTarget(name: "mt-probe", dependencies: ["TbaredgeCore"]),
        // Try the real gestures (volume/brightness) from the terminal.
        .executableTarget(name: "edge-demo", dependencies: ["TbaredgeCore"]),
        // Fires trackpad actuations one by one to pick the haptic click.
        .executableTarget(name: "haptic-probe", dependencies: ["TbaredgeCore"]),
        // The menu-bar app. Bundle and sign it with scripts/bundle.sh.
        .executableTarget(
            name: "Tbaredge",
            dependencies: [
                "TbaredgeCore",
                .product(name: "Sparkle", package: "Sparkle"),
            ]
        ),
        .testTarget(name: "TbaredgeCoreTests", dependencies: ["TbaredgeCore"]),
    ]
)
