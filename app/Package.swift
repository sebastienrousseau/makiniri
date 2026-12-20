// swift-tools-version: 6.0
// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The macOS host. No package dependencies (D13): only the SDK.
// Deployment target and supported versions are separate decisions:
// the target is macOS 26, support is what has been qualified (D11).

import PackageDescription

let strict: [SwiftSetting] = [.unsafeFlags(["-warnings-as-errors"])]

let package = Package(
    name: "Makiniri",
    platforms: [.macOS("26.0")],
    products: [
        .executable(name: "Makiniri", targets: ["Makiniri"]),
        .executable(name: "MakiniriFixtureA", targets: ["MakiniriFixtureA"]),
        .executable(name: "MakiniriFixtureB", targets: ["MakiniriFixtureB"]),
        .executable(name: "MakiniriFixtureC", targets: ["MakiniriFixtureC"]),
        .executable(name: "MakiniriFixtureD", targets: ["MakiniriFixtureD"]),
        .executable(name: "makiniri-fixture-driver", targets: ["MakiniriFixtureDriver"]),
        .executable(name: "makiniri-strip-preview", targets: ["MakiniriStripPreview"]),
        .executable(name: "makiniri-update", targets: ["MakiniriUpdateTool"]),
    ],
    targets: [
        .target(name: "MakiniriPlatform", swiftSettings: strict),
        .target(name: "MakiniriHost", dependencies: ["MakiniriPlatform", "Tiling"], swiftSettings: strict),
        .executableTarget(name: "Makiniri", dependencies: ["MakiniriHost"], swiftSettings: strict),
        .target(name: "FixtureKit", swiftSettings: strict),
        .target(name: "FixtureDriving", dependencies: ["FixtureKit"], swiftSettings: strict),
        .target(name: "Tiling", dependencies: ["FixtureKit", "MakiniriPlatform"], swiftSettings: strict),
        .executableTarget(name: "MakiniriFixtureA", dependencies: ["FixtureKit"], swiftSettings: strict),
        .executableTarget(name: "MakiniriFixtureB", dependencies: ["FixtureKit"], swiftSettings: strict),
        .executableTarget(name: "MakiniriFixtureC", dependencies: ["FixtureKit"], swiftSettings: strict),
        .executableTarget(name: "MakiniriFixtureD", dependencies: ["FixtureKit"], swiftSettings: strict),
        .executableTarget(name: "MakiniriFixtureDriver", dependencies: ["FixtureDriving"], swiftSettings: strict),
        .executableTarget(name: "MakiniriStripPreview", dependencies: ["Tiling"], swiftSettings: strict),
        .executableTarget(name: "MakiniriUpdateTool", dependencies: ["MakiniriHost"], swiftSettings: strict),
        .testTarget(
            name: "MakiniriPlatformTests",
            dependencies: ["MakiniriPlatform", "MakiniriHost", "FixtureKit", "FixtureDriving", "Tiling"],
            swiftSettings: strict
        ),
    ]
)
