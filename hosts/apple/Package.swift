// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "DenguiApple",
  platforms: [
    .macOS(.v14),
    .iOS(.v17),
  ],
  products: [
    .library(name: "DenguiApple", targets: ["DenguiApple"]),
  ],
  targets: [
    .target(
      name: "DenguiBridge",
      path: "CBridge",
      publicHeadersPath: "include"
    ),
    .target(
      name: "DenguiApple",
      dependencies: ["DenguiBridge"],
      path: ".",
      exclude: [
        "App",
        "CBridge",
        "Examples",
        "Tests",
        "bridge.h",
        "TodoModels.swift",
        "Package.swift",
      ],
      sources: [
        "Capture.swift",
        "DebugServer.swift",
        "SQLiteStore.swift",
        "SubscriptionRuntime.swift",
        "EffectRuntime.swift",
        "HostPlugins.swift",
        "DengCore.swift",
        "DengWireBinary.swift",
        "DengCapabilities.generated.swift",
        "DengSemanticProtocol.generated.swift",
        "DengSemanticModels.swift",
        "DengSemanticControls.swift",
        "DengSemanticUI.swift",
        "DengInlineContent.swift",
        "DengMotion.swift",
        "DengBars.swift",
        "DengGraphic.swift",
        "DengGestures.swift",
      ],
      resources: [
        .process("PrivacyInfo.xcprivacy"),
        .process("DengShaders.metal"),
      ],
      linkerSettings: [
        .linkedLibrary("sqlite3"),
      ]
    ),
    .target(
      name: "DenguiBridgeTestStubs",
      path: "Tests/DenguiBridgeTestStubs",
      publicHeadersPath: "include"
    ),
    .testTarget(
      name: "DenguiAppleTests",
      dependencies: ["DenguiApple", "DenguiBridgeTestStubs"],
      path: "Tests/DenguiAppleTests"
    ),
  ]
)
