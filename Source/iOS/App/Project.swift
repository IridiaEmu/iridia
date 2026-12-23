import ProjectDescription

// The Live Activity appex is described as a faithful target (GameActivity.swift EXCLUDED,
// mirroring the original pbxproj membershipException) and gets its own scheme, BUT it is
// NOT embedded into / depended on by the app — the original pbxproj had no Iridia->appex
// PBXTargetDependency or embed phase either (plan risk #9). Keeping the embed OFF means the
// `Iridia (AppStore)` app scheme builds without touching the appex, so the app gate stays green.
//
// Known latent issue (pre-existing, surfaced not fixed): the appex's Live_ActivityLiveActivity.swift
// references GameActivityAttributes, defined ONLY in GameActivity.swift — which the original
// EXCLUDES from the appex. So the appex is not standalone-buildable as configured upstream.
// Set APP_EMBEDS_APPEX = true only after deciding how the appex should resolve GameActivityAttributes.
let APP_EMBEDS_APPEX = false

// MARK: - Project-level base settings
//
// These flags live in the COMMON XCBuildConfiguration block of the original
// hand-maintained pbxproj — NOT in any xcconfig. They MUST be carried explicitly
// or the C++/ObjC++ bridge files (which #include Dolphin core headers) won't
// compile. Verified against `xcodebuild -showBuildSettings` of the original
// "Release (AppStore)" config: c++20 + libc++.
// gc-emu: the JIT acquisition layer (JitManager, StikDebug launcher, JitStreamer,
// ptrace/debugger tricks) is not compiled into App Store builds at all.
let gcemuNoJitExcluded: [Path] = ["Common/Jit/**", "Common/Services/JitAcquisitionService.swift"]
// 3DS is on from 1.3. `TUIST_IRIDIA3DS=0 tuist generate` builds the app without the 3DS core and its screens.
let iridia3DS = Environment.iridia3ds.getBoolean(default: true)
let ctrExcluded: [Path] = iridia3DS ? [] : ["Common/Swift/CTR/**"]

let projectBase: SettingsDictionary = [
    "CLANG_CXX_LANGUAGE_STANDARD": "c++23",  // 2603: Dolphin headers use std::to_underlying / C++23 string_view,
    "CLANG_CXX_LIBRARY": "libc++",
    // 2603: JitInterface.h now includes MachineContext.h, whose arch guards need the CMake-side
    // architecture macros; the app's ObjC++ bridges include Dolphin headers without CMake.
    // gc-emu: GCEMU_NO_JIT compiles out every JIT / StikDebug / debugger path (App Store build).
    "GCC_PREPROCESSOR_DEFINITIONS": "$(inherited) _M_ARM_64=1 _ARCH_64=1 GCEMU_NO_JIT=1",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS": iridia3DS ? "$(inherited) GCEMU_NO_JIT IRIDIA_3DS" : "$(inherited) GCEMU_NO_JIT",
    "ENABLE_BITCODE": "NO",
    "EXCLUDED_ARCHS": "i386 armv7 x86_64",
    "GCC_C_LANGUAGE_STANDARD": "gnu11",
    "CLANG_ENABLE_MODULES": "YES",
    "CLANG_ENABLE_OBJC_ARC": "YES",
    "CLANG_ENABLE_OBJC_WEAK": "YES",
    "MTL_FAST_MATH": "NO",
]

// MARK: - Configurations
//
// Per the plan: PRODUCT_BUNDLE_IDENTIFIER and CODE_SIGN_ENTITLEMENTS must be set
// per-Configuration here (target-config level), not via Target.bundleId/entitlements,
// because Tuist's single-valued target params emit a target-level setting that
// outranks the [config=...] conditionals in BundleIdentifier.xcconfig.
let dfEnt = "DolphiniOS/DolphiniOS.entitlements"
let appStoreEnt = "DolphiniOS/Iridia AppStore.entitlements"

func appCfg(_ name: String, debug: Bool, bundleId: String, entitlements: String) -> Configuration {
    let xc: Path = "Project/Config/Presets/\(name).xcconfig"
    let settings: SettingsDictionary = [
        "PRODUCT_BUNDLE_IDENTIFIER": .string(bundleId),
        "CODE_SIGN_ENTITLEMENTS": .string(entitlements),
    ]
    return debug
        ? .debug(name: .configuration(name), settings: settings, xcconfig: xc)
        : .release(name: .configuration(name), settings: settings, xcconfig: xc)
}

struct AppConfig {
    let name: String
    let debug: Bool
    let bundleId: String
    let entitlements: String
}

let configTable: [AppConfig] = [
    AppConfig(name: "Debug (Non-Jailbroken)",         debug: true,  bundleId: "com.joemattiello.Iridia-debug",            entitlements: dfEnt),
    AppConfig(name: "Debug (Jailbroken)",             debug: true,  bundleId: "com.joemattiello.Iridia-debug-jb",         entitlements: dfEnt),
    AppConfig(name: "Debug (AppStore)",               debug: true,  bundleId: "app.iridia",                  entitlements: appStoreEnt),
    AppConfig(name: "Release (Non-Jailbroken)",       debug: false, bundleId: "com.joemattiello.Iridia",                  entitlements: dfEnt),
    AppConfig(name: "Release (Beta, Non-Jailbroken)", debug: false, bundleId: "com.joemattiello.Iridia-njb-patreon-beta", entitlements: dfEnt),
    AppConfig(name: "Release (Jailbroken)",           debug: false, bundleId: "com.joemattiello.Iridia-jb",               entitlements: dfEnt),
    AppConfig(name: "Release (TrollStore)",           debug: false, bundleId: "com.joemattiello.Iridia-ts",               entitlements: dfEnt),
    AppConfig(name: "Release (AppStore)",             debug: false, bundleId: "app.iridia",                  entitlements: appStoreEnt),
    AppConfig(name: "Release (Beta, Jailbroken)",     debug: false, bundleId: "com.joemattiello.Iridia-patreon-beta-jb",  entitlements: dfEnt),
    AppConfig(name: "Release (Beta, TrollStore)",     debug: false, bundleId: "com.joemattiello.Iridia-ts-patreon-beta", entitlements: dfEnt),
]

// gc-emu: free Apple ID ("Personal Team") signing mode for on-device testing.
//   TUIST_GCEMU_FREE_TEAM=1 TUIST_GCEMU_BUNDLE_PREFIX=com.you.gcemu tuist generate
// Personal teams can't use the memory-limit entitlements or another developer's App Group,
// and the thumbnail/Quick Look extensions would need their own profiles, so this mode uses
// a minimal entitlements file and leaves those extensions out. App behaviour is unchanged
// (SharedDefaults falls back to standard defaults without the App Group).
let freeTeam = Environment.gcemuFreeTeam.getBoolean(default: false)
let freeBundlePrefix = Environment.gcemuBundlePrefix.getString(default: "com.example.gcemu")
let freeTeamEnt = "Project/Entitlements/FreeTeam.entitlements"

let appConfigs: [Configuration] = configTable.map {
    appCfg(
        $0.name, debug: $0.debug,
        bundleId: freeTeam && $0.bundleId.hasPrefix("com.joemattiello") ? freeBundlePrefix + $0.bundleId.dropFirst("com.joemattiello".count) : $0.bundleId,
        entitlements: freeTeam ? freeTeamEnt : $0.entitlements)
}

/// Extension bundle ids are `<app id>.<suffix>` so each of the 8 app ids gets its own
/// extension id (App Store validation requires the prefix match).
func extensionConfigs(suffix: String) -> [Configuration] {
    configTable.map { cfg in
        let settings: SettingsDictionary = ["PRODUCT_BUNDLE_IDENTIFIER": .string("\(cfg.bundleId).\(suffix)")]
        return cfg.debug
            ? .debug(name: .configuration(cfg.name), settings: settings)
            : .release(name: .configuration(cfg.name), settings: settings)
    }
}

// Project-level configs: reuse the same preset xcconfigs (no per-target settings).
// The project needs the full custom config list or Tuist defaults to Debug/Release
// and the target configs won't have a matching project config to inherit from.
func projCfg(_ name: String, debug: Bool) -> Configuration {
    let xc: Path = "Project/Config/Presets/\(name).xcconfig"
    return debug
        ? .debug(name: .configuration(name), settings: [:], xcconfig: xc)
        : .release(name: .configuration(name), settings: [:], xcconfig: xc)
}

let projectConfigs: [Configuration] = [
    projCfg("Debug (Non-Jailbroken)",         debug: true),
    projCfg("Debug (Jailbroken)",             debug: true),
    projCfg("Debug (AppStore)",               debug: true),
    projCfg("Release (Non-Jailbroken)",       debug: false),
    projCfg("Release (Beta, Non-Jailbroken)", debug: false),
    projCfg("Release (Jailbroken)",           debug: false),
    projCfg("Release (TrollStore)",           debug: false),
    projCfg("Release (AppStore)",             debug: false),
    projCfg("Release (Beta, Jailbroken)",     debug: false),
    projCfg("Release (Beta, TrollStore)",     debug: false),
]

// Appex / tests: don't reuse the app's preset xcconfigs (they carry the app's
// bundle-id logic). Plain named configs so scheme config names line up.
func plainCfg(_ name: String, debug: Bool, settings: SettingsDictionary = [:]) -> Configuration {
    debug ? .debug(name: .configuration(name), settings: settings)
          : .release(name: .configuration(name), settings: settings)
}

// Same 10 config names/debug-ness as the project, no preset xcconfig.
let secondaryConfigs: [Configuration] = [
    plainCfg("Debug (Non-Jailbroken)",         debug: true),
    plainCfg("Debug (Jailbroken)",             debug: true),
    plainCfg("Debug (AppStore)",               debug: true),
    plainCfg("Release (Non-Jailbroken)",       debug: false),
    plainCfg("Release (Beta, Non-Jailbroken)", debug: false),
    plainCfg("Release (Jailbroken)",           debug: false),
    plainCfg("Release (TrollStore)",           debug: false),
    plainCfg("Release (AppStore)",             debug: false),
    plainCfg("Release (Beta, Jailbroken)",     debug: false),
    plainCfg("Release (Beta, TrollStore)",     debug: false),
]

// MARK: - Scripts (pre-compile; core build MUST precede Sources)

let preScripts: [TargetScript] = [
    // Guards against ButtonType.h (C++ source of truth) and TCButtonType.swift (Swift mirror)
    // drifting numerically apart -- see the script's header comment for the history (audit
    // defect #17, commit b32af2a26e). Runs first and fails fast, before the ~6 minute core
    // build, on a plain system python3 (no venv dependency).
    .pre(
        script: #"""
        python3 "$SRCROOT/Project/Scripts/check_button_types.py" || { echo "error: ButtonType.h (C++) and TCButtonType.swift (Swift) have drifted -- see the drift linter output above"; exit 1; }
        """#,
        name: "Check Button Type Drift",
        inputPaths: [
            "$(SRCROOT)/../../Core/InputCommon/ControllerInterface/iOS/ButtonType.h",
            "$(SRCROOT)/DolphiniOS/UI/Emulation/TouchController/TCButtonType.swift",
        ],
        basedOnDependencyAnalysis: false
    ),
    .pre(
        path: "Project/Scripts/SetUpPython.sh",
        name: "Setup Python",
        basedOnDependencyAnalysis: false
    ),
    .pre(
        script: """
        set -euo pipefail
        SCRIPT="$PROJECT_DIR/../../../BuildiOSXCFramework.py"
        slice=""
        case "${PLATFORM_NAME}" in
          iphoneos)          platform="OS64";           slice="PVlibDolphin-ios" ;;
          iphonesimulator)   platform="SIMULATORARM64"; slice="PVlibDolphin-ios-sim" ;;
          appletvos)         platform="TVOS";           slice="PVlibDolphin-tvos" ;;
          appletvsimulator)  platform="SIMULATOR_TVOS"; slice="PVlibDolphin-tvos-sim" ;;
          macosx)
            if [[ "${SUPPORTS_MACCATALYST:-}" == "YES" || "${EFFECTIVE_PLATFORM_NAME:-}" == "-maccatalyst" ]]; then
              platform="MAC_CATALYST"
            else
              echo "Error: macOS (non-Catalyst) is not supported by this script."; exit 1
            fi ;;
          *) echo "Error: Unsupported PLATFORM_NAME: ${PLATFORM_NAME}"; exit 1 ;;
        esac
        # CI jobs that build every slice up front (build.yml, testflight.yml, release.yml) set
        # DOL_SKIP_CORE_BUILD=1: rebuilding here repeated the configure and the core's link once per
        # archive. The fresh slice below is still synced into the build products.
        prebuilt="$PROJECT_DIR/../../../build/xcframework/${slice}.framework"
        if [[ "${DOL_SKIP_CORE_BUILD:-}" == "1" && -n "${slice}" && -d "${prebuilt}" ]]; then
          echo "DOL_SKIP_CORE_BUILD=1: using the ${slice}.framework this job already built"
        else
          echo "Building PVlibDolphin for platform: ${platform} (CONFIGURATION=${CONFIGURATION})"
          /usr/bin/python3 "${SCRIPT}" -p "${platform}" -v
        fi
        # Xcode's ProcessXCFramework step copies the slice into BUILT_PRODUCTS_DIR BEFORE this phase
        # has rebuilt it, so the first app build after any core change would link and embed the
        # PREVIOUS core (undefined new symbols at best, a silently stale engine at worst). Put the
        # slice that was just built where the linker and the embed step will look for it.
        fresh="$PROJECT_DIR/../../../build/xcframework/${slice}.framework"
        if [[ -n "${slice}" && -d "${fresh}" && -n "${BUILT_PRODUCTS_DIR:-}" ]]; then
          mkdir -p "${BUILT_PRODUCTS_DIR}/${slice}.framework"
          /usr/bin/rsync -a --delete "${fresh}/" "${BUILT_PRODUCTS_DIR}/${slice}.framework/"
          echo "Synced fresh ${slice}.framework into ${BUILT_PRODUCTS_DIR}"
        fi
        """,
        name: "Build Dolphin Core",
        outputPaths: [
            "$(SRCROOT)/../../../build/xcframework/PVlibDolphin-ios-sim.framework",
            "$(SRCROOT)/../../../build/xcframework/PVlibDolphin-ios.framework",
            "$(SRCROOT)/../../../build/xcframework/PVlibDolphin-tvos.framework",
            "$(SRCROOT)/../../../build/xcframework/PVlibDolphin-tvos-sim.framework",
        ],
        basedOnDependencyAnalysis: false
    ),
    .pre(
        path: "Project/Scripts/UpdateStoryboardStrings.sh",
        name: "Update Storyboard Strings",
        basedOnDependencyAnalysis: false
    ),
    .pre(
        script: #""$PROJECT_DIR/venv/bin/python3" "$PROJECT_DIR/Project/Scripts/UpdateCoreStrings.py" "$PROJECT_DIR/../../../Languages/po/" "$PROJECT_DIR/Common/UI/Localization""#,
        name: "Update Core Strings",
        inputPaths: ["$(PROJECT_DIR)/../../../Languages/po/en.po"],
        outputPaths: ["$(DERIVED_FILE_DIR)/UpdateCoreStrings_dummy.txt"]
    ),
    .pre(
        script: #""$PROJECT_DIR/venv/bin/python3" "$PROJECT_DIR/Project/Scripts/TransferCoreStringsToStoryboard.py" "$PROJECT_DIR/DolphiniOS" "$PROJECT_DIR/Common/UI/Localization/""#,
        name: "Transfer Core Strings to Storyboard Strings",
        basedOnDependencyAnalysis: false
    ),
]

// MARK: - Sentry dSYM upload (post-compile)
//
// Replicates the "Upload Debug Symbols to Sentry" run-script phase the Sentry installer added to
// the gitignored Iridia.xcodeproj. sentry-cli auto-discovers the gitignored Source/iOS/App/.sentryclirc
// (which holds the auth token) from the working dir at build time — the token never lives here.
// SENTRY_ORG/SENTRY_PROJECT are inline as the installer wrote them. The `if which sentry-cli` guard
// makes it a no-op (warning only) when sentry-cli isn't installed or upload fails, so it never
// breaks a build (e.g. CI without sentry-cli or network).
let uploadDsymScript: TargetScript = .post(
    script: """
    # This script is responsible for uploading debug symbols and source context for Sentry.
    if [[ "$(uname -m)" == arm64 ]]; then
      export PATH="/opt/homebrew/bin:$PATH"
    fi

    if which sentry-cli >/dev/null; then
      export SENTRY_ORG=provenance-emu
      export SENTRY_PROJECT=iridia
      ERROR=$(sentry-cli debug-files upload --include-sources "$DWARF_DSYM_FOLDER_PATH" 2>&1 >/dev/null)
      if [ ! $? -eq 0 ]; then
        echo "warning: sentry-cli - $ERROR"
      fi
    else
      echo "warning: sentry-cli not installed, download from https://github.com/getsentry/sentry-cli/releases"
    fi
    """,
    name: "Upload Debug Symbols to Sentry",
    inputPaths: [
        "${DWARF_DSYM_FOLDER_PATH}/${DWARF_DSYM_FILE_NAME}/Contents/Resources/DWARF/${TARGET_NAME}",
    ],
    basedOnDependencyAnalysis: false
)

// MARK: - Iridia app target

let Iridia = Target.target(
    name: "Iridia",
    destinations: [.iPhone, .iPad, .appleTv, .macWithiPadDesign, .macCatalyst, .appleVisionWithiPadDesign],
    product: .app,
    bundleId: "com.joemattiello.Iridia", // placeholder; real per-config ids set in appConfigs
    deploymentTargets: .multiplatform(iOS: "26.0", tvOS: "17.0"),  // gc-emu: our minimum is iOS 26
    // The 3DS build adds the 3DS file types (scripts/make_3ds_plist.py writes Info-3DS.plist from Info.plist).
    infoPlist: .file(path: iridia3DS ? "DolphiniOS/Info-3DS.plist" : "DolphiniOS/Info.plist"),
    sources: [
        // The legacy ObjC/UIKit settings view controllers under Common/UI/Settings/ are the
        // iOS-only settings UI. They use UIKit APIs that are unavailable on tvOS (UISlider,
        // UISwitch, UIStepper, UITableViewStyleInsetGrouped, touch APIs). The live tvOS settings
        // UI is SwiftUI (SettingsRootView.swift / TVRootView). These ObjC sources are not used on
        // tvOS, so exclude the ObjC sources (*.m/*.mm) from the tvOS build and re-add them
        // iOS/Catalyst-only (see the Common globs below). We keep the *.swift and *.h files
        // unconditional: the SwiftUI settings views live under that dir, and the headers must
        // stay on the bridging header path.
        .glob("DolphiniOS/**/*.{swift,h}"),
        .glob("DolphiniOS/**/*.{m,mm}"),
        // NOTE: GameActivity.swift (Common/Swift/Activity) defines GameActivityManager, used by
        // the app (ControllerExtensions, EmulationScreen, PauseMenuView, PauseGestureTracker).
        // In the original pbxproj it is a membershipEXCEPTION on the appex's "Activity" synchronized
        // folder — i.e. EXCLUDED from the appex, kept in the app. So it stays in the app glob.
        .glob("Common/**/*.{swift,h}", excluding: gcemuNoJitExcluded + ctrExcluded),
        // PGOFlush.c (the Iridia PGO profile-flush shim) is the only plain C source in the app.
        // The {m,mm} globs below don't match *.c, so include it explicitly. Unconditional: the
        // shim must build on both iOS and tvOS (its weak __llvm_profile_* refs no-op on a
        // non-instrumented shipping core, so this never changes normal-build behavior).
        .glob("Common/**/*.c"),
        // The screen-filter Metal sources (Common/Swift/Shaders/*.metal) build the app's
        // default.metallib, which FilterChain loads. The old hand-kept pbxproj compiled them; when
        // release builds moved to this project (126aa2b8ff) nothing globbed *.metal, the library
        // went missing and every screen filter silently stopped drawing.
        .glob("Common/**/*.metal"),
        .glob(
            "Common/**/*.{m,mm}",
            excluding: ["Common/UI/Settings/**/*.{m,mm}"] + gcemuNoJitExcluded + ctrExcluded
        ),
        .glob(
            "Common/UI/Settings/**/*.{m,mm}",
            compilationCondition: .when([.ios, .catalyst])
        ),
    ],
    resources: .resources([
        "DolphiniOS/Assets.xcassets",
        "DolphiniOS/PrivacyInfo.xcprivacy",   // gc-emu: app privacy manifest (no tracking, no data collected)
        "Common/Assets.xcassets",
        "Common/DolphinAssets.xcassets",
        // Display face for chrome (design spec §1). Flat in the bundle so UIAppFonts names resolve.
        "Common/Resources/Fonts/*.ttf",
        "Common/Resources/Fonts/OFL.txt",
        "Common/Resources/Legal/*",   // gc-emu: GPL text + third-party list for Acknowledgements
        // These are iOS UIKit xibs/storyboards (touch controller, boot notices, JIT-wait) with an
        // iPhone/iPad-only targeted device family — ibtool rejects them for tvOS ("iOS xibs do not
        // support target device type tv"). tvOS uses the SwiftUI UI, not these, so include them on
        // iOS/Catalyst only and keep them out of the tvOS build.
        .glob(pattern: "DolphiniOS/**/*.storyboard", inclusionCondition: .when([.ios, .catalyst])),
        .glob(pattern: "DolphiniOS/**/*.xib", inclusionCondition: .when([.ios, .catalyst])),
        "DolphiniOS/**/*.strings",
        "DolphiniOS/*.lproj/**",
        // The "Core" strings table (DOLCoreLocalizedString + the L(...) helper). Without it no
        // translation resolves at runtime.
        "Common/UI/Localization/*.lproj/**",
        "Project/Assets/DefaultPreferences.plist",
        "Project/Assets/Logger.ini",
        "Project/Assets/cacert.pem",
        .folderReference(path: "../../../Data/Sys"),
        .folderReference(path: "Project/Assets/compiled_shaders"),
    ] + (iridia3DS ? ["Common/Swift/CTR/Localization/*.lproj/**"] : [])),
    entitlements: nil, // per-config via CODE_SIGN_ENTITLEMENTS in appConfigs
    scripts: preScripts + [],
    dependencies: [
        .xcframework(path: "../../../build/xcframework/PVlibDolphin.xcframework"),
        // MoltenVK (Vulkan-on-Metal ICD) is iOS-only: the prebuilt xcframework has only
        // ios device/simulator slices (no tvOS slice), and the core never builds/links it
        // (CMake gates MoltenVK to APPLE AND NOT IOS, and tvOS is IOS=TRUE in the toolchain).
        // The Vulkan backend dlopen's MoltenVK.framework at runtime — no direct link — so
        // excluding it from tvOS just makes the (unused) Vulkan backend unavailable there;
        // tvOS renders via native Metal. Linking it on tvOS makes Xcode look for a nonexistent
        // tvOS slice and fail. Condition keeps iOS linking byte-for-byte unchanged.
        .xcframework(path: "../../../Externals/MoltenVK-iOS/MoltenVK.xcframework", condition: .when([.ios])),
        // gc-emu: the Wii U core (Cemu, interpreter only), built by Externals/Cemu/ios/build_core.sh. iPhone and iPad only.
        .xcframework(path: "../../../build/xcframework/IridiaCafeCore.xcframework", condition: .when([.ios])),
    ] + (iridia3DS ? [.xcframework(path: "../../../build/xcframework/IridiaCtrCore.xcframework", condition: .when([.ios]))] : []) + [
        .package(product: "PVWebServer"),
        // WS-4 nearby sharing + continuity handoff. Depends on PVSyncRules (the
        // shared "what may leave the device" table) and on PVWebServer, whose route
        // registry it hangs its HTTP API off.
        .package(product: "PVContinuity"),
        .package(product: "PVHelp"),
        // WS-5 CloudKit sync. PVCloudSync depends on PVSyncRules (the shared
        // "what may leave the device" allow-list, also consumed by WS-4), so
        // both are listed in `packages:` below. If WS-4 lands a PVSyncRules
        // entry too, keep ONE — a duplicate `.local(path:)` fails generation.
        .package(product: "PVSyncRules"),
        .package(product: "PVCloudSync"),
        .package(product: "PVLibrarySnapshot"),
        .package(product: "GCControlsCore", condition: .when([.ios])),  // gc-emu
        .package(product: "GCControlsUI", condition: .when([.ios])),  // gc-emu
        .package(product: "IridiaPerformance", condition: .when([.ios])),  // gc-emu: device tiers + presets
        .package(product: "IridiaStore", condition: .when([.ios])),  // gc-emu: Unlock Full Version + free play sessions
        .package(product: "Zip"),
        .package(product: "PLzmaSDK", condition: .when([.ios])),  // gc-emu: .7z/.xz import (vendored)
        .package(product: "SWCompression"),
        .package(product: "UICollectionViewLeftAlignedLayout"),
        .sdk(name: "ReplayKit", type: .framework),
        .sdk(name: "AVFoundation", type: .framework),
        .sdk(name: "UniformTypeIdentifiers", type: .framework),
        .sdk(name: "MetalKit", type: .framework),
        .sdk(name: "GameController", type: .framework),
        // App Intents (LaunchGameIntent etc.) — without an explicit AppIntents.framework
        // dependency, Xcode's appintentsmetadataprocessor skips extraction entirely ("No
        // AppIntents.framework dependency found"), silently leaving Shortcuts/Siri phrases
        // unregistered even though the intents compile fine. Available iOS/tvOS 16+.
        .sdk(name: "AppIntents", type: .framework),
        // CoreMotion is iOS-only: the framework does not exist in the tvOS SDK (ld fails with
        // "framework 'CoreMotion' not found"). All source uses are already #if canImport(CoreMotion)
        // gated, so nothing references it on tvOS — only this link line pulls it in. Gate to
        // iOS/Catalyst to match the MoltenVK pattern above and keep iOS linking unchanged.
        .sdk(name: "CoreMotion", type: .framework, condition: .when([.ios, .catalyst])),
        // WidgetKit for `EcosystemSurfaceRefresher`'s `WidgetCenter.reloadTimelines(ofKind:)` call
        // after every snapshot write. iOS/Catalyst only — RecentGamesWidget doesn't exist on tvOS.
        .sdk(name: "WidgetKit", type: .framework, condition: .when([.ios, .catalyst])),
        // appex embed intentionally OFF (faithful to original; see APP_EMBEDS_APPEX note above).
    ] + (APP_EMBEDS_APPEX ? [.target(name: "LiveActivityExtension")] : [])
      + [.target(name: "IridiaTopShelf", condition: .when([.tvos]))]
      + (freeTeam ? [] : [.target(name: "IridiaThumbnail", condition: .when([.ios, .catalyst]))])
      + (freeTeam ? [] : [.target(name: "IridiaQuickLookPreview", condition: .when([.ios, .catalyst]))]),
    settings: .settings(
        base: projectBase.merging([
            "ARCHS": "arm64",
            "EXCLUDED_ARCHS": "x86_64",
            "ONLY_ACTIVE_ARCH": "NO",
            "CODE_SIGN_STYLE": "Automatic",
            "ENABLE_HARDENED_RUNTIME": "YES",
            "ENABLE_STRICT_OBJC_MSGSEND": "NO",
            "ENABLE_USER_SCRIPT_SANDBOXING": "NO",
            "GENERATE_INFOPLIST_FILE": "YES",
            "INFOPLIST_FILE": .string(iridia3DS ? "DolphiniOS/Info-3DS.plist" : "DolphiniOS/Info.plist"),
            "INFOPLIST_FILE[sdk=appletv*]": "DolphiniOS/Info-TV.plist",
            "INFOPLIST_KEY_GCSupportsControllerUserInteraction": "YES",
            "INFOPLIST_KEY_GCSupportsGameMode": "YES",
            "INFOPLIST_KEY_LSApplicationCategoryType": "public.app-category.entertainment",
            "INFOPLIST_KEY_LSSupportsOpeningDocumentsInPlace": "YES",
            "INFOPLIST_KEY_NSPhotoLibraryAddUsageDescription": "Used to save gameplay clips you record with Instant Replay.",
            "INFOPLIST_KEY_NSSupportsLiveActivities": "YES",
            "INFOPLIST_KEY_NSSupportsLiveActivitiesFrequentUpdates": "YES",
            "INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents": "YES",
            "INFOPLIST_KEY_UILaunchStoryboardName": "LaunchScreen",
            // Main.storyboard deleted (dead — AppDelegate sets config.storyboard = nil and roots
            // SwiftUI via UIHostingController). Empty on all platforms; tvOS already shipped empty.
            "INFOPLIST_KEY_UIMainStoryboardFile": "",
            "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad": "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight",
            "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone": "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight",
            "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"],
            // The bridging header imports basename-only headers (AudioSessionManager.h etc.)
            // scattered across Common/ and DolphiniOS/ subdirs. The original pbxproj resolved
            // these via the target header map built from synchronized-folder .h membership;
            // Tuist's source globs don't populate that map identically, so add the subtrees to
            // the quote-include search path. $(inherited) is load-bearing: it keeps
            // Common.xcconfig's Core/** + Library paths (target base outranks the xcconfig).
            "USER_HEADER_SEARCH_PATHS": ["$(inherited)", "$(SRCROOT)/Common/**", "$(SRCROOT)/DolphiniOS/**"],
            "MARKETING_VERSION": "1.3.2",
            "CURRENT_PROJECT_VERSION": "39",
            // Literal name (not $(TARGET_NAME)): Tuist resolves PRODUCT_NAME at generate time;
            // scheme-specific home-screen labels stay on DOL_APP_DISPLAY_NAME in preset xcconfigs.
            "PRODUCT_NAME": "Iridia",
            "SUPPORTS_MACCATALYST": "YES",
            "SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD": "YES",
            "SWIFT_VERSION": "5.0",
            "SWIFT_OBJC_INTEROP_MODE": "objc",
            "SWIFT_EMIT_LOC_STRINGS": "YES",
            "TARGETED_DEVICE_FAMILY": "1,2,3,6",
            "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
            "ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS": "YES",
            "ASSETCATALOG_COMPILER_APPICON_NAME": "$(DOL_APP_ICON_ASSET_NAME)",
            "ASSETCATALOG_COMPILER_APPICON_NAME[sdk=appletv*]": "$(DOL_APP_ICON_ASSET_NAME_TV)",
            // Tuist's .recommended defaults inject the MORE-SPECIFIC appletvos*/appletvsimulator* keys
            // pointing at the stock "App Icon & Top Shelf Image" name, which outranks the appletv*
            // override above and makes actool look for an asset that doesn't exist (ours is
            // "tvOS Icons") — App Store then rejects with missing CFBundlePrimaryIcon + Top Shelf Image
            // Wide. Pin the specific keys to our real brandassets so every tvOS SDK variant agrees.
            "ASSETCATALOG_COMPILER_APPICON_NAME[sdk=appletvos*]": "$(DOL_APP_ICON_ASSET_NAME_TV)",
            "ASSETCATALOG_COMPILER_APPICON_NAME[sdk=appletvsimulator*]": "$(DOL_APP_ICON_ASSET_NAME_TV)",
            "LLVM_LTO[config=Release (AppStore)]": "YES_THIN",
            "LLVM_LTO[config=Release (Beta, Jailbroken)]": "YES_THIN",
            "LLVM_LTO[config=Release (Beta, Non-Jailbroken)]": "YES_THIN",
            "LLVM_LTO[config=Release (Beta, TrollStore)]": "YES_THIN",
            "LLVM_LTO[config=Release (Jailbroken)]": "YES_THIN",
            "LLVM_LTO[config=Release (Non-Jailbroken)]": "YES_THIN",
            "LLVM_LTO[config=Release (TrollStore)]": "YES_THIN",

        ]),
        configurations: appConfigs,
        defaultSettings: .recommended(excluding: ["ASSETCATALOG_COMPILER_LAUNCHIMAGE_NAME"])
    )
)

// MARK: - Live Activity appex

let liveActivity = Target.target(
    name: "LiveActivityExtension",
    destinations: [.iPhone, .iPad, .macCatalyst],
    product: .appExtension,
    bundleId: "com.joemattiello.Iridia.Live-Activity",
    deploymentTargets: .multiplatform(iOS: "18.2"),
    infoPlist: .file(path: "Live Activity/Info.plist"),
    sources: [
        .glob("Live Activity/**/*.swift"),
        // WS-A (RecentGamesWidget) resolves the TODO below: GameActivityAttributes, referenced by
        // Live_ActivityLiveActivity.swift, is defined only in GameActivity.swift. That file only
        // needs Foundation + ActivityKit (no bridging header, no app-only types), so it compiles
        // standalone into the appex same as it does into the app — added here rather than
        // duplicated. NOTE: the original pbxproj EXCLUDED it (membershipException); this is a
        // deliberate deviation, still gated by `APP_EMBEDS_APPEX = false` above so it doesn't
        // change what the app scheme builds.
        .glob("Common/Swift/Activity/GameActivity.swift"),
    ],
    resources: ["Live Activity/LiveActivityAssets.xcassets"],
    entitlements: .file(path: "Live ActivityExtension.entitlements"),
    dependencies: [
        .sdk(name: "SwiftUI", type: .framework),
        .sdk(name: "WidgetKit", type: .framework),
        // RecentGamesWidget reads the App Group snapshot directly.
        .package(product: "PVLibrarySnapshot"),
    ],
    settings: .settings(
        base: [
            "SKIP_INSTALL": "YES",
            "CLANG_CXX_LANGUAGE_STANDARD": "gnu++23",
            "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
            "TARGETED_DEVICE_FAMILY": "1,2",
            "SWIFT_VERSION": "5.0",
            "DEVELOPMENT_TEAM": "S32Z3HMYVQ",
            "ASSETCATALOG_COMPILER_WIDGET_BACKGROUND_COLOR_NAME": "WidgetBackground",
            "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
            "INFOPLIST_FILE": "Live Activity/Info.plist",
            // The appex must NOT inherit the app's ObjC bridging header (it pulls in
            // AudioSessionManager.h and the whole Dolphin core header tree). GameActivity.swift
            // only needs Foundation + ActivityKit.
            "SWIFT_OBJC_BRIDGING_HEADER": "",
            // Same fix as `extensionTarget()` below, same reason: without this, Tuist doesn't
            // merge in CFBundleIdentifier/CFBundleExecutable, which was latent (the appex isn't
            // embedded, so nothing validated it) until RecentGamesWidget made
            // `appintentsmetadataprocessor` write a non-empty Metadata.appintents — the
            // AppIntentsSSUTraining phase that then runs fails with "Unable to parse Info.plist"
            // against the under-filled plist. Confirmed empirically 2026-09-24.
            "GENERATE_INFOPLIST_FILE": "YES",
        ],
        configurations: secondaryConfigs
    )
)

// MARK: - Unit tests

let IridiaTests = Target.target(
    name: "IridiaTests",
    destinations: [.iPhone, .iPad],
    product: .unitTests,
    bundleId: "com.joemattiello.IridiaTests",
    // gc-emu: match the app's iOS 26 minimum, or `@testable import Iridia` won't compile.
    deploymentTargets: .multiplatform(iOS: "26.0"),
    infoPlist: .default,
    sources: ["DolphiniOSTests/**/*.swift"],
    // A folder reference (not a glob) keeps `Skins/<name>.deltaskin/` intact inside the test bundle.
    resources: [.folderReference(path: "DolphiniOSTests/Fixtures/Skins"), .folderReference(path: "DolphiniOSTests/Fixtures/Games")],
    dependencies: [
        .target(name: "Iridia"),
        // `.target(name: "Iridia")` alone doesn't make a package the app links importable here —
        // AppIntentsTests needs `LibrarySnapshot`/`LibrarySnapshotGame` fixtures directly.
        .package(product: "PVLibrarySnapshot"),
        // SkinLibraryTests zips the skin fixture with `Zip.zipFiles`.
        .package(product: "Zip"),
    ],
    settings: .settings(
        base: [
            "CLANG_CXX_LANGUAGE_STANDARD": "gnu++17",
            "SWIFT_VERSION": "5.0",
            // The test target uses `@testable import Iridia` and doesn't need its own
            // ObjC bridging header, so clear it (see the identical fix on the
            // LiveActivityExtension target above). That alone isn't sufficient though:
            // with SWIFT_ENABLE_EXPLICIT_MODULES, `@testable import Iridia` makes the
            // Swift explicit-module dependency scanner re-resolve Iridia's OWN bridging
            // header (Common/Swift/BridgingHeader.h) using IridiaTests' Clang search
            // paths, not Iridia's — so IridiaTests also needs Iridia's
            // USER_HEADER_SEARCH_PATHS (quote-includes like "AudioSessionManager.h"
            // resolve via Common/** and DolphiniOS/**) or the scan fails with
            // "'AudioSessionManager.h' file not found" even though IridiaTests itself
            // never imports that header directly.
            "SWIFT_OBJC_BRIDGING_HEADER": "",
            "USER_HEADER_SEARCH_PATHS": ["$(inherited)", "$(SRCROOT)/Common/**", "$(SRCROOT)/DolphiniOS/**"],
        ],
        configurations: secondaryConfigs
    )
)

// MARK: - App extensions (Top Shelf, Quick Look)
//
// Tuist 4.x rejects a tvOS-only extension dependency on a multiplatform app, so the
// Top Shelf target is declared for iOS+tvOS and only EMBEDDED on tvOS via `.when`.
// All three extensions link PVLibrarySnapshot and system frameworks only. They must
// never inherit the app's bridging header or the Dolphin core.
let extensionEntitlements: Path = "Project/Entitlements/Extension.entitlements"

func extensionTarget(
    name: String,
    suffix: String,
    destinations: Destinations,
    deploymentTargets: DeploymentTargets,
    infoPlist: InfoPlist,
    sources: SourceFilesList,
    resources: ResourceFileElements? = nil,
    deviceFamily: String,
    frameworks: [String]
) -> Target {
    Target.target(
        name: name,
        destinations: destinations,
        product: .appExtension,
        bundleId: "com.joemattiello.Iridia.\(suffix)", // placeholder; real per-config ids in extensionConfigs
        deploymentTargets: deploymentTargets,
        infoPlist: infoPlist,
        sources: sources,
        resources: resources,
        entitlements: .file(path: extensionEntitlements),
        dependencies: [.package(product: "PVLibrarySnapshot")] + frameworks.map { .sdk(name: $0, type: .framework) },
        settings: .settings(
            base: [
                "SKIP_INSTALL": "YES",
                "SWIFT_VERSION": "5.0",
                "SWIFT_OBJC_BRIDGING_HEADER": "",
                "SWIFT_OBJC_INTEROP_MODE": "objc",
                "CODE_SIGN_STYLE": "Automatic",
                "DEVELOPMENT_TEAM": "S32Z3HMYVQ",
                "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
                "TARGETED_DEVICE_FAMILY": .string(deviceFamily),
                "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks"],
                "MARKETING_VERSION": "1.3.2",
                "CURRENT_PROJECT_VERSION": "39",
                // DEVIATION from brief: without this, Tuist does NOT merge the partial
                // Info.plist with generated CFBundleIdentifier/CFBundleExecutable/etc:
                // it copies the .file() plist as-is (INFOPLIST_FILE alone, no
                // GENERATE_INFOPLIST_FILE). The app target only gets the merge because
                // its `defaultSettings: .recommended(...)` implies it; extension targets
                // here use the settings() default, which does not. Without this the
                // built appex's CFBundleIdentifier is nil and ValidateEmbeddedBinary fails
                // ("Embedded binary's bundle identifier is not prefixed with the parent
                // app's bundle identifier"). Confirmed empirically 2026-09-24.
                "GENERATE_INFOPLIST_FILE": "YES",
            ],
            configurations: extensionConfigs(suffix: suffix)
        )
    )
}

let topShelf = extensionTarget(
    name: "IridiaTopShelf",
    suffix: "topshelf",
    destinations: [.iPhone, .iPad, .appleTv],
    deploymentTargets: .multiplatform(iOS: "17.0", tvOS: "17.0"),
    infoPlist: .file(path: "../Extensions/IridiaTopShelf/Info.plist"),
    sources: ["../Extensions/IridiaTopShelf/**/*.swift"],
    resources: ["../Extensions/IridiaTopShelf/PrivacyInfo.xcprivacy"],
    deviceFamily: "1,2,3",
    // TVServices does not exist on the iOS slice; the source imports it under
    // `#if os(tvOS)` and Xcode auto-links Swift-imported frameworks, so link nothing here.
    frameworks: []
)

let thumbnail = extensionTarget(
    name: "IridiaThumbnail",
    suffix: "thumbnail",
    destinations: [.iPhone, .iPad, .macCatalyst],
    deploymentTargets: .multiplatform(iOS: "17.0"),
    infoPlist: .file(path: "../Extensions/IridiaThumbnail/Info.plist"),
    sources: ["../Extensions/IridiaThumbnail/**/*.swift"],
    resources: ["../Extensions/IridiaThumbnail/PrivacyInfo.xcprivacy"],
    deviceFamily: "1,2",
    frameworks: ["QuickLookThumbnailing"]
)

let preview = extensionTarget(
    name: "IridiaQuickLookPreview",
    suffix: "preview",
    destinations: [.iPhone, .iPad, .macCatalyst],
    deploymentTargets: .multiplatform(iOS: "17.0"),
    infoPlist: .file(path: "../Extensions/IridiaQuickLookPreview/Info.plist"),
    sources: [
        "../Extensions/IridiaQuickLookPreview/**/*.swift",
        "../Extensions/IridiaThumbnail/PlaceholderRenderer.swift",
    ],
    resources: ["../Extensions/IridiaQuickLookPreview/PrivacyInfo.xcprivacy"],
    deviceFamily: "1,2",
    frameworks: ["QuickLook"]
)

// MARK: - Schemes

let appStoreEnvVars: [String: EnvironmentVariable] = [ : ]

let schemes: [Scheme] = [
    .scheme(
        name: "Iridia (AppStore)",
        shared: true,
        buildAction: .buildAction(targets: ["Iridia"]),
        testAction: .targets(["IridiaTests"], configuration: .configuration("Debug (AppStore)")),
        runAction: .runAction(
            configuration: .configuration("Release (AppStore)"),
            arguments: .arguments(environmentVariables: appStoreEnvVars),
            // gc-emu: runs from Xcode use local StoreKit testing (no App Store Connect needed).
            options: .options(storeKitConfigurationPath: "Common/Store/Iridia.storekit")
        ),
        archiveAction: .archiveAction(configuration: .configuration("Release (AppStore)")),
        profileAction: .profileAction(configuration: .configuration("Release (AppStore)")),
        analyzeAction: .analyzeAction(configuration: .configuration("Debug (AppStore)"))
    ),
    .scheme(
        name: "Iridia (NJB)",
        shared: true,
        buildAction: .buildAction(targets: ["Iridia"]),
        testAction: .targets(["IridiaTests"], configuration: .configuration("Debug (Non-Jailbroken)")),
        // gc-emu: no LLDB JIT bless hook; App Store builds never use JIT.
        runAction: .runAction(configuration: .configuration("Release (Non-Jailbroken)"),
                              options: .options(storeKitConfigurationPath: "Common/Store/Iridia.storekit")),
        archiveAction: .archiveAction(configuration: .configuration("Release (Non-Jailbroken)")),
        profileAction: .profileAction(configuration: .configuration("Release (Non-Jailbroken)")),
        analyzeAction: .analyzeAction(configuration: .configuration("Debug (Non-Jailbroken)"))
    ),
    .scheme(
        name: "Iridia (JB)",
        shared: true,
        buildAction: .buildAction(targets: ["Iridia"]),
        testAction: .targets(["IridiaTests"], configuration: .configuration("Debug (Jailbroken)")),
        // gc-emu: no LLDB JIT bless hook; App Store builds never use JIT.
        runAction: .runAction(configuration: .configuration("Release (Jailbroken)")),
        archiveAction: .archiveAction(configuration: .configuration("Release (Jailbroken)")),
        profileAction: .profileAction(configuration: .configuration("Release (Jailbroken)")),
        analyzeAction: .analyzeAction(configuration: .configuration("Debug (Jailbroken)"))
    ),
    .scheme(
        name: "Live ActivityExtension",
        shared: true,
        buildAction: .buildAction(targets: ["LiveActivityExtension"]),
        runAction: .runAction(configuration: .configuration("Release (Non-Jailbroken)")),
        archiveAction: .archiveAction(configuration: .configuration("Release (Non-Jailbroken)"))
    ),
]

// MARK: - Project

let project = Project(
    name: "Iridia",
    options: .options(
        defaultKnownRegions: ["en", "Base", "ja"],
        developmentRegion: "en",
        // The original project does not use Tuist's synthesized resource/string accessors;
        // its .strings files produced invalid Swift (TuistStrings+Iridia.swift syntax error).
        disableBundleAccessors: true,
        disableSynthesizedResourceAccessors: true
    ),
    packages: [
        .local(path: "../PVWebServer"),
        .local(path: "../PVContinuity"),
        .local(path: "../PVSyncRules"),
        .local(path: "../PVHelp"),
        .local(path: "../PVLibrarySnapshot"),
        .local(path: "../../../Packages/GCControls"),  // gc-emu: our touch controls + smart mapping
        .local(path: "../../../Packages/IridiaPerformance"),  // gc-emu: device tiers, presets, thermal governor
        .local(path: "../../../Packages/IridiaStore"),  // gc-emu: StoreKit 2 unlock + free play timer
        .local(path: "../../../Packages/PLzmaSDK"),  // gc-emu: vendored (local), so Xcode 27 allows its unsafeFlags; .7z/.xz import
        // PVSyncRules is declared once above and shared by PVContinuity (WS-4)
        // and PVCloudSync (WS-5); a duplicate .local(path:) fails tuist generate.
        .local(path: "../PVCloudSync"),
        .remote(url: "https://github.com/marmelroy/Zip.git", requirement: .upToNextMajor(from: "2.1.2")),
        .remote(url: "https://github.com/tsolomko/SWCompression.git", requirement: .upToNextMajor(from: "4.9.0")),
        .remote(url: "https://github.com/OatmealDome/UICollectionViewLeftAlignedLayout", requirement: .upToNextMajor(from: "1.0.0")),
        // Sentry crash/error reporting (added via the Sentry installer; replicated here so it
        // survives `tuist generate`, which regenerates the gitignored Iridia.xcodeproj). Pinned to
        // the resolved major; Package.resolved had 8.58.3 (installer floor was 8.0.0).
        // Floor 9.29.2 (IRIDIA-A6): 9.29.1's static binary drops the `isMetricKitEvent` category
        // unless the app links with -ObjC, and SentryClient.prepareEvent calls it, so every
        // MetricKit diagnostic crashed the app. CI resolves fresh (Package.resolved is
        // gitignored), so the floor is what keeps 9.29.1 out.
    ],
    settings: .settings(
        base: projectBase,
        configurations: projectConfigs,
        defaultSettings: .recommended
    ),
    targets: [Iridia, liveActivity, IridiaTests, topShelf, thumbnail, preview],
    schemes: schemes
)
