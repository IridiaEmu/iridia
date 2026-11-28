// Copyright 2026 DolphiniOS Project
// SPDX-License-Identifier: GPL-2.0-or-later

#if os(iOS)
import GCControlsCore
import XCTest

@testable import Iridia

/// Edit Layout for GameCube must save where the GameCube pad in a game reads its layout, and a pad already in a
/// game must pick the change up.
@MainActor
final class GCEmuLayoutTests: XCTestCase {
  private var directory: URL!
  private var store: LayoutOverrideStore!
  private let portrait = CGRect(x: 0, y: 0, width: 393, height: 852)
  private let moved = LayoutOverrides(items: ["a": ItemOverride(dx: 0.1, dy: -0.05, scale: 1.2)])

  override func setUp() {
    super.setUp()
    directory = FileManager.default.temporaryDirectory.appendingPathComponent("GCEmuLayoutTests-\(UUID().uuidString)")
    store = LayoutOverrideStore(directory: directory)
  }

  override func tearDown() {
    try? FileManager.default.removeItem(at: directory)
    super.tearDown()
  }

  private func pad(editing: Bool = false) -> GCEmuTouchPadView {
    let view = GCEmuTouchPadView(frame: portrait, store: store)
    view.isEditing = editing
    view.layoutIfNeeded()
    return view
  }

  func test_aLayoutEditedInTheEditor_isTheOneAGameLoads() {
    pad(editing: true).saveLayout(moved)
    XCTAssertEqual(pad().currentOverrides, moved)
  }

  func test_aPadAlreadyInAGame_picksUpTheEdit() {
    let playing = pad()
    XCTAssertEqual(playing.currentOverrides, LayoutOverrides())
    pad(editing: true).saveLayout(moved)
    RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    XCTAssertEqual(playing.currentOverrides, moved)
  }

  func test_reset_putsBothOrientationsBack() {
    let editor = pad(editing: true)
    editor.saveLayout(moved)
    let landscape = GCEmuTouchPadView(frame: CGRect(x: 0, y: 0, width: 852, height: 393), store: store)
    landscape.isEditing = true
    landscape.layoutIfNeeded()
    landscape.saveLayout(moved)
    editor.resetLayout()
    XCTAssertEqual(pad().currentOverrides, LayoutOverrides())
    let check = GCEmuTouchPadView(frame: CGRect(x: 0, y: 0, width: 852, height: 393), store: store)
    check.layoutIfNeeded()
    XCTAssertEqual(check.currentOverrides, LayoutOverrides())
  }

  func test_resetAllLayouts_clearsTheGameCubeLayouts() {
    pad(editing: true).saveLayout(moved)
    GCEmuTouchPadView.resetAllLayouts(store: store)
    XCTAssertEqual(pad().currentOverrides, LayoutOverrides())
  }

  func test_theEditorAndTheGame_useTheSameStore() {
    XCTAssertEqual(GCEmuTouchPadView.layoutStore().directoryURL, LayoutOverrideStore.defaultDirectory())
  }
}
#endif
