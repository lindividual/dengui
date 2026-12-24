///|
fn Project::plist(self : Project, mac~ : Bool) -> String {
  let title = escape_markup(self.name)
  let platform = if mac {
    (
      #|<key>LSMinimumSystemVersion</key><string>14.0</string>
      #|<key>NSPrincipalClass</key><string>NSApplication</string>
      #|<key>NSHighResolutionCapable</key><true/>
    )
  } else {
    (
      #|<key>MinimumOSVersion</key><string>17.0</string>
      #|<key>UIDeviceFamily</key><array><integer>1</integer><integer>2</integer></array>
      #|<key>UISupportedInterfaceOrientations</key>
      #|<array>
      #|<string>UIInterfaceOrientationPortrait</string>
      #|<string>UIInterfaceOrientationLandscapeLeft</string>
      #|<string>UIInterfaceOrientationLandscapeRight</string>
      #|</array>
      #|<key>UISupportedInterfaceOrientations~ipad</key>
      #|<array>
      #|<string>UIInterfaceOrientationPortrait</string>
      #|<string>UIInterfaceOrientationPortraitUpsideDown</string>
      #|<string>UIInterfaceOrientationLandscapeLeft</string>
      #|<string>UIInterfaceOrientationLandscapeRight</string>
      #|</array>
      #|<key>UIApplicationSceneManifest</key>
      #|<dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict>
      #|<key>UILaunchScreen</key><dict/>
    )
  }
  (
    #|<?xml version="1.0" encoding="UTF-8"?>
    #|<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    #|<plist version="1.0"><dict>
    $|<key>CFBundleIdentifier</key><string>\{self.id}</string>
    $|<key>CFBundleName</key><string>\{title}</string>
    $|<key>CFBundleDisplayName</key><string>\{title}</string>
    #|<key>CFBundleExecutable</key><string>DenguiApp</string>
    #|<key>CFBundlePackageType</key><string>APPL</string>
    #|<key>CFBundleShortVersionString</key><string>1.0</string>
    #|<key>CFBundleVersion</key><string>1</string>
    $|<key>DenguiSlice</key><string>\{self.slice}</string>
    $|\{platform}
    #|</dict></plist>
    #|
  )
}

///|
async fn AppBuild::mac_archive(self : AppBuild) -> String {
  let log = run_cmd_checked(
    "moon",
    [
      "build",
      "--target",
      "native",
      "--release",
      "--output-json",
      "--target-dir",
      "_build/dengui-macos-14",
      self.project.entry,
    ],
    self.root,
    extra_env={ "MACOSX_DEPLOYMENT_TARGET": "14.0" },
  )
  guard @lib.parse_native_artifact_from_moon_log(log) is Some(lib) else {
    fail("no native app archive found")
  }
  lib
}

///|
async fn AppBuild::apple(
  self : AppBuild,
  mac~ : Bool,
  device~ : Bool,
  capture~ : Bool = false,
) -> String {
  require(!capture || !device, "iOS capture requires a simulator")
  let (platform, target, archive) = if mac {
    let arch = run_cmd_checked("uname", ["-m"], self.root).trim().to_owned()
    ("macosx", arch + "-apple-macosx14.0", self.mac_archive())
  } else {
    let kind = if device { "device" } else { "simulator" }
    let lib = ios_archives(self.root, self.project.entry, self.sdk, [kind])[0]
    if device {
      ("iphoneos", "arm64-apple-ios17.0", lib)
    } else {
      ("iphonesimulator", "arm64-apple-ios17.0-simulator", lib)
    }
  }
  let dest = self.out + "/" + self.project.id + ".app"
  let contents = if mac { dest + "/Contents" } else { dest }
  let resources = if mac { contents + "/Resources" } else { dest }
  let bin = if mac { contents + "/MacOS" } else { dest }
  @fs.mkdir(bin, recursive=true, allow_existing=true)
  @fs.mkdir(resources, recursive=true, allow_existing=true)
  @fs.write_text(contents + "/Info.plist", self.project.plist(mac~))
  @fs.write_binary(
    resources + "/PrivacyInfo.xcprivacy",
    @fs.read_binary(self.sdk + "/hosts/apple/PrivacyInfo.xcprivacy"),
  )
  let sdk = run_cmd_checked(
      "xcrun",
      ["--sdk", platform, "--show-sdk-path"],
      self.sdk,
    )
    .trim()
    .to_owned()
  ignore(
    run_cmd_checked(
      "xcrun",
      [
        "--sdk", platform, "swiftc", "-swift-version", "6", "-O", "-target", target,
        "-sdk", sdk, "-Xcc", "-isysroot", "-Xcc", sdk, "-Xlinker", "-syslibroot",
        "-Xlinker", sdk,
      ] +
      (if capture {
        ["-D", if mac { "DENGUI_SEMANTIC_PROBE" } else { "DENGUI_IOS_CAPTURE" }]
      } else {
        []
      }) +
      [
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
        if mac && capture {
          "App/DenguiCapture.swift"
        } else {
          "App/DenguiApp.swift"
        },
        "-import-objc-header",
        "bridge.h",
        archive,
        "-lsqlite3",
        "-lm",
        "-o",
        bin + "/DenguiApp",
      ],
      self.sdk + "/hosts/apple",
    ),
  )
  if mac {
    ignore(
      run_cmd_checked("codesign", ["--force", "--sign", "-", dest], self.sdk),
    )
    ignore(
      run_cmd_checked("codesign", ["--verify", "--strict", dest], self.sdk),
    )
  }
  dest
}
