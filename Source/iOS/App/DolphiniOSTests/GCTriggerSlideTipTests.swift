// SPDX-License-Identifier: GPL-2.0-or-later

#if os(iOS)
import XCTest

@testable import Iridia

final class GCTriggerSlideTipTests: XCTestCase {
  private let key = "gc_trigger_slide_tip_count"
  private var saved: Any?

  override func setUp() {
    saved = UserDefaults.standard.object(forKey: key)
    UserDefaults.standard.removeObject(forKey: key)
  }

  override func tearDown() {
    UserDefaults.standard.set(saved, forKey: key)
  }

  func testTipShowsTwiceThenStops() {
    var shown: [String] = []
    let token = NotificationCenter.default.addObserver(forName: .dolShowSnackbar, object: nil, queue: nil) { note in
      shown.append(note.userInfo?[EmulationToast.textKey] as? String ?? "")
    }
    defer { NotificationCenter.default.removeObserver(token) }
    XCTAssertTrue(GCTriggerSlideTip.wanted)
    GCTriggerSlideTip.show(left: false)
    GCTriggerSlideTip.show(left: true)
    XCTAssertFalse(GCTriggerSlideTip.wanted)
    GCTriggerSlideTip.show(left: false)
    XCTAssertEqual(shown, [L("Slide down while holding R to press it all the way"), L("Slide down while holding L to press it all the way")])
  }
}
#endif
