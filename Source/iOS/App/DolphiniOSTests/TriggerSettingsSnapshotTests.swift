// Copyright 2026 DolphiniOS Project
// SPDX-License-Identifier: GPL-2.0-or-later

#if os(iOS) && DEBUG
import GCControlsUI
import SwiftUI
import UIKit
import XCTest

@testable import Iridia

/// Renders Advanced → Triggers (live test, threshold, dead zone, light press) and the GameCube layout editor's
/// toolbar and Triggers menu at phone, small phone, landscape and iPad sizes, for checking every language.
/// Skipped unless TEST_RUNNER_TRIGGER_SNAPSHOT_DIR is exported; run once per `-testLanguage`.
@MainActor
final class TriggerSettingsSnapshotTests: XCTestCase {
  private static let outputDirKey = "TRIGGER_SNAPSHOT_DIR"
  private static let sizes: [(String, CGSize)] = [
    ("phone", CGSize(width: 393, height: 852)),
    ("small", CGSize(width: 320, height: 568)),
    ("landscape", CGSize(width: 852, height: 393)),
    ("ipad", CGSize(width: 1024, height: 768)),
  ]

  func testRenderTriggerSettings() throws {
    guard let dir = ProcessInfo.processInfo.environment[Self.outputDirKey], !dir.isEmpty else {
      throw XCTSkip("set \(Self.outputDirKey) to render trigger settings")
    }
    let language = Bundle.main.preferredLocalizations.first ?? "xx"
    let outputDir = URL(fileURLWithPath: dir, isDirectory: true)
    try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    for (name, size) in Self.sizes {
      let settings = render(NavigationStack { MenuScreen(model: triggersModel()) }, size: size, scene: scene)
      try XCTUnwrap(settings.pngData()).write(to: outputDir.appendingPathComponent("\(language)-settings-\(name).png"))
      let editor = render(TouchOverlayLayoutEditorView(padKind: .gameCube, overGame: false) {}, size: size, scene: scene)
      try XCTUnwrap(editor.pngData()).write(to: outputDir.appendingPathComponent("\(language)-editor-\(name).png"))
      let menu = render(tapMenuStandIn, size: size, scene: scene)
      try XCTUnwrap(menu.pngData()).write(to: outputDir.appendingPathComponent("\(language)-tapmenu-\(name).png"))
    }
  }

  private func triggersModel() -> MenuModel {
    var state = PlayerScreenState.empty(PlayerState(
      kind: .gameCube, port: 4, deviceQualifier: "MFi/0/Xbox Wireless Controller", wiiExtension: 0, isSideways: false))
    state.showsAdvanced = true
    state.advanced = [AdvancedGroupState(
      owner: .gcPad, groupId: AdvancedSettingGroups.gcTriggersGroup, title: L("Triggers"),
      settings: LivePlayerScreenIO().numericSettings(owner: .gcPad, group: AdvancedSettingGroups.gcTriggersGroup, port: 4))]
    var actions = PlayerScreenActions(
      deviceListDestination: { AnyView(EmptyView()) }, profileListDestination: { AnyView(EmptyView()) },
      saveProfileAs: {}, resetProfile: {}, clearAll: {}, toggleCapture: { _ in }, clearBinding: { _ in },
      resetBinding: { _ in }, setPointerMode: { _ in }, recenterPointer: {}, setDragGain: { _ in },
      setGyroSensitivity: { _ in }, setInvertX: { _ in }, setInvertY: { _ in }, setShakeToWiggle: { _ in },
      setMotionPointer: { _ in }, toggleAdvanced: {}, setNumericSetting: { _, _ in },
      expressionDestination: { _ in AnyView(EmptyView()) }, advancedMotionDestination: { AnyView(EmptyView()) },
      stickFeelDestination: { AnyView(EmptyView()) })
    actions.triggerReadout = { AnyView(TriggerReadoutView(port: 4)) }
    let model = PlayerScreenModelBuilder.make(state: state, actions: actions, platform: .ios)
    return MenuModel(sections: model.sections.filter { $0.id.hasPrefix("advanced-gcPad") || $0.id == "advanced" })
  }

  /// The Triggers menu's contents, which a render can't open: the same pickers and caption in a list.
  private var tapMenuStandIn: some View {
    List {
      Picker(L("Tap on L"), selection: .constant(TriggerTap.full)) {
        Text(L("Full Press")).tag(TriggerTap.full)
        Text(L("Light Press")).tag(TriggerTap.light)
      }
      Picker(L("Tap on R"), selection: .constant(TriggerTap.light)) {
        Text(L("Full Press")).tag(TriggerTap.full)
        Text(L("Light Press")).tag(TriggerTap.light)
      }
      Text(L("A light press clicks when you slide down or press harder.")).font(.footnote)
    }
  }

  private func render<V: View>(_ view: V, size: CGSize, scene: UIWindowScene) -> UIImage {
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(origin: .zero, size: size)
    let host = UIHostingController(rootView: view)
    window.rootViewController = host
    window.isHidden = false
    window.layoutIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 2
    let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
    window.isHidden = true
    return image
  }
}
#endif
