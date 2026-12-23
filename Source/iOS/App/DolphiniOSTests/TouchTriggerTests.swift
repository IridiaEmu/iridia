// Copyright 2026 DolphiniOS Project
// SPDX-License-Identifier: GPL-2.0-or-later

import GCControlsCore
import GCControlsUI
import XCTest

@testable import Iridia

/// The on-screen L and R: what a tap, a slide and a firm press send, and how long a quick tap holds.
@MainActor
final class TouchTriggerTests: XCTestCase {
  private typealias Pad = TouchControllerView

  func test_byDefault_aTapOnL_isAFullPress_andOnR_aLightOne() {
    let settings = TouchControllerSettings()
    XCTAssertTrue(Pad.pressesFully(isL: true, settings: settings))
    XCTAssertFalse(Pad.pressesFully(isL: false, settings: settings))
  }

  func test_eachTriggersTap_canBeChosen() {
    var settings = TouchControllerSettings()
    settings.lTap = .light
    settings.rTap = .full
    XCTAssertFalse(Pad.pressesFully(isL: true, settings: settings))
    XCTAssertTrue(Pad.pressesFully(isL: false, settings: settings))
  }

  func test_digitalTriggers_makeBothFull() {
    var settings = TouchControllerSettings()
    settings.lTap = .light
    settings.digitalTriggers = true
    XCTAssertTrue(Pad.pressesFully(isL: true, settings: settings))
    XCTAssertTrue(Pad.pressesFully(isL: false, settings: settings))
  }

  func test_aLightTouch_isAHalfPress_withoutTheClick() {
    let value = Pad.lightValue(travel: 0, force: nil)
    XCTAssertEqual(value, Pad.lightPress, accuracy: 0.001)
    XCTAssertFalse(Pad.clicks(value))
  }

  func test_aPartialSlide_pressesDeeper_withoutTheClick() {
    let value = Pad.lightValue(travel: Pad.clickTravel / 2, force: nil)
    XCTAssertGreaterThan(value, Pad.lightPress)
    XCTAssertFalse(Pad.clicks(value))
  }

  func test_aSlideOfTheFixedDistance_clicks_andMovingUpDoesNothing() {
    XCTAssertTrue(Pad.clicks(Pad.lightValue(travel: Pad.clickTravel, force: nil)))
    XCTAssertTrue(Pad.clicks(Pad.lightValue(travel: Pad.clickTravel * 3, force: nil)))
    XCTAssertEqual(Pad.lightValue(travel: -40, force: nil), Pad.lightPress, accuracy: 0.001)
  }

  func test_aFirmPress_clicks_whereTheScreenReadsForce() {
    XCTAssertTrue(Pad.clicks(Pad.lightValue(travel: 0, force: Pad.clickForce)))
    XCTAssertFalse(Pad.clicks(Pad.lightValue(travel: 0, force: Pad.clickForce / 2)))
  }

  func test_aFullPress_clicks() {
    XCTAssertTrue(Pad.clicks(1))
  }

  func test_aQuickTap_isHeldLongEnoughForTheGameToReadIt() {
    XCTAssertEqual(Pad.releaseDelay(heldFor: 0) ?? 0, Pad.minimumHold, accuracy: 0.0001)
    XCTAssertEqual(Pad.releaseDelay(heldFor: 0.02) ?? 0, Pad.minimumHold - 0.02, accuracy: 0.0001)
    XCTAssertNil(Pad.releaseDelay(heldFor: Pad.minimumHold))
    XCTAssertNil(Pad.releaseDelay(heldFor: 1))
    XCTAssertGreaterThanOrEqual(Pad.minimumHold, 2.0 / 60, "at least two frames at 60 fps")
  }

  func test_theTapSettings_defaultToLFullAndRLight_andAreSaved() {
    let defaults = UserDefaults.standard
    let saved = (defaults.object(forKey: GCTouchTriggerTap.lKey), defaults.object(forKey: GCTouchTriggerTap.rKey))
    defer {
      defaults.set(saved.0, forKey: GCTouchTriggerTap.lKey)
      defaults.set(saved.1, forKey: GCTouchTriggerTap.rKey)
    }
    defaults.removeObject(forKey: GCTouchTriggerTap.lKey)
    defaults.removeObject(forKey: GCTouchTriggerTap.rKey)
    XCTAssertEqual(GCTouchTriggerTap.l, .full)
    XCTAssertEqual(GCTouchTriggerTap.r, .light)
    GCTouchTriggerTap.r = .full
    XCTAssertEqual(GCTouchTriggerTap.r, .full)
  }

  // MARK: R FULL button

  private final class FakeTouch: UITouch {
    var point = CGPoint.zero
    override func location(in view: UIView?) -> CGPoint { point }
    override var timestamp: TimeInterval { 1 }
  }

  /// The center of an item in a pad that has room for its layout at full size.
  private func pad(_ orientation: SkinOrientation, fullR: Bool) -> (Pad, CGPoint) {
    let layout = BuiltinSkins.default.layout(orientation)
    let view = Pad(frame: CGRect(x: 0, y: 0, width: layout.mappingSize.width, height: layout.mappingSize.height))
    view.store = PadStateStore()
    view.orientation = orientation
    view.settings.hapticsEnabled = false
    view.settings.showsFullR = fullR
    view.layoutIfNeeded()
    let frame = layout.items.first { $0.input == .rFull }!.frame
    return (view, CGPoint(x: frame.midX, y: frame.midY))
  }

  func test_rFull_pressesRAllTheWayInOneTap_andLetsGo() {
    for orientation in SkinOrientation.allCases {
      let (view, center) = pad(orientation, fullR: true)
      var state = PadState.neutral
      view.onStateChange = { state = PadState(packed: $0) }
      let touch = FakeTouch()
      touch.point = center
      view.touchesBegan([touch], with: nil)
      XCTAssertEqual(state.triggerR, 255)
      XCTAssertTrue(state.buttons.contains(.r))
      view.touchesEnded([touch], with: nil)
      XCTAssertEqual(state.triggerR, 0)
      XCTAssertFalse(state.buttons.contains(.r))
    }
  }

  func test_rFull_isHiddenUnlessChosen() {
    for orientation in SkinOrientation.allCases {
      let (view, center) = pad(orientation, fullR: false)
      let shown = pad(orientation, fullR: true).0
      XCTAssertEqual(view.controlFrames.count, shown.controlFrames.count - 1)
      XCTAssertFalse(view.controlFrames.contains { $0.contains(center) })
    }
    XCTAssertFalse(TouchControllerSettings().showsFullR)
  }
}
