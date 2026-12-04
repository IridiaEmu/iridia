// SPDX-License-Identifier: GPL-2.0-or-later
//
// gc-emu: Wii U layouts with an external display connected: the external screen gets the TV picture (the
// GamePad after Swap screens), the phone one picture at most, and the external picture keeps 16:9.

import CoreGraphics
import XCTest
@testable import Iridia

final class WiiUExternalScreenTests: XCTestCase {
  private func prefs(_ mode: WiiULayoutMode, swap: Bool = false) -> WiiUScreenPrefs {
    var p = WiiUScreenPrefs()
    p.layout = mode
    p.swap = swap
    p.tvWindowInGamePad = true
    return p
  }

  func testTVOnlyShowsNothingOnThePhone() {
    for swap in [false, true] {
      let plan = WiiUExternalPlan(prefs: prefs(.tvOnly, swap: swap))
      XCTAssertEqual(plan.externalShows, .tv)
      XCTAssertFalse(plan.phoneShowsPicture)
    }
  }

  func testOtherLayoutsPutTheGamePadOnThePhone() {
    for mode in [WiiULayoutMode.pip, .gamePad, .split] {
      let plan = WiiUExternalPlan(prefs: prefs(mode))
      XCTAssertEqual(plan.externalShows, .tv, "\(mode)")
      XCTAssertTrue(plan.phoneShowsPicture, "\(mode)")
      let l = WiiUScreenLayout.compute(prefs: plan.phonePrefs, size: CGSize(width: 440, height: 956),
                                       safe: (62, 0, 34, 0), isPad: false)
      XCTAssertEqual(l.mainShows, .gamePad, "\(mode)")
      XCTAssertNil(l.second, "\(mode)")
    }
  }

  func testSwapPutsTheGamePadOnTheExternalScreen() {
    for mode in [WiiULayoutMode.pip, .gamePad, .split] {
      let plan = WiiUExternalPlan(prefs: prefs(mode, swap: true))
      XCTAssertEqual(plan.externalShows, .gamePad, "\(mode)")
      let l = WiiUScreenLayout.compute(prefs: plan.phonePrefs, size: CGSize(width: 956, height: 440),
                                       safe: (0, 62, 21, 62), isPad: false)
      XCTAssertEqual(l.mainShows, .tv, "\(mode)")
      XCTAssertNil(l.second, "\(mode)")
    }
  }

  func testThePlanLeavesTheSavedSettingsAlone() {
    let p = prefs(.pip, swap: true)
    _ = WiiUExternalPlan(prefs: p)
    XCTAssertEqual(p.layout, .pip)
    XCTAssertTrue(p.swap)
  }

  func testExternalPictureKeeps16by9() {
    for size in [CGSize(width: 1920, height: 1080), CGSize(width: 1280, height: 1024), CGSize(width: 3440, height: 1440),
                 CGSize(width: 720, height: 480)] {
      let r = WiiUExternalPlan.fit(size)
      XCTAssertEqual(r.width / r.height, 16.0 / 9.0, accuracy: 0.001)
      XCTAssertTrue(CGRect(origin: .zero, size: size).insetBy(dx: -0.01, dy: -0.01).contains(r))
      XCTAssertTrue(abs(r.width - size.width) < 0.01 || abs(r.height - size.height) < 0.01, "fills one side")
      XCTAssertEqual(r.midX, size.width / 2, accuracy: 0.01)
      XCTAssertEqual(r.midY, size.height / 2, accuracy: 0.01)
    }
    XCTAssertEqual(WiiUExternalPlan.fit(.zero), .zero)
  }
}
