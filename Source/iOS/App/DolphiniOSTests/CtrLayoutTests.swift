// SPDX-License-Identifier: GPL-2.0-or-later
//
// 3DS layouts on every supported screen: both screens keep their shape and stay inside the safe area, controls
// never cover the bottom screen, and bottom-screen touches map to the 3DS touch screen's corners.

#if canImport(IridiaCtrCore)
import CoreGraphics
import XCTest
@testable import Iridia

final class CtrLayoutTests: XCTestCase {
  // (portrait size, portrait safe area, isPad): smallest supported phone, 6.3", 6.9", iPhone Duo folded and open,
  // iPad 11", iPad 12.9", iPad split view halves.
  private let devices: [(CGSize, CtrScreenLayout.Safe, Bool)] = [
    (CGSize(width: 375, height: 667), .init(top: 20, left: 0, bottom: 0, right: 0), false),
    (CGSize(width: 466, height: 678), .init(top: 59, left: 0, bottom: 34, right: 0), false),
    (CGSize(width: 669, height: 951), .init(top: 59, left: 0, bottom: 34, right: 0), false),
    (CGSize(width: 597, height: 834), .init(top: 24, left: 0, bottom: 20, right: 0), true),
    (CGSize(width: 402, height: 874), .init(top: 62, left: 0, bottom: 34, right: 0), false),
    (CGSize(width: 440, height: 956), .init(top: 62, left: 0, bottom: 34, right: 0), false),
    (CGSize(width: 834, height: 1194), .init(top: 24, left: 0, bottom: 20, right: 0), true),
    (CGSize(width: 1024, height: 1366), .init(top: 24, left: 0, bottom: 20, right: 0), true),
  ]

  private func landscape(_ d: (CGSize, CtrScreenLayout.Safe, Bool)) -> (CGSize, CtrScreenLayout.Safe) {
    let s = d.1
    let safe = d.2 ? CtrScreenLayout.Safe(top: 24, left: 0, bottom: 20, right: 0)
                   : CtrScreenLayout.Safe(top: 0, left: s.top, bottom: s.bottom > 0 ? 21 : 0, right: s.top)
    return (CGSize(width: d.0.height, height: d.0.width), safe)
  }

  private func check(_ l: CtrScreenLayout, size: CGSize, safe: CtrScreenLayout.Safe, _ name: String, overlay: Bool = false) {
    let area = CGRect(x: safe.left, y: safe.top, width: size.width - safe.left - safe.right,
                      height: size.height - safe.top - safe.bottom).insetBy(dx: -0.5, dy: -0.5)
    if let t = l.top {
      XCTAssertEqual(t.width / t.height, CtrScreenLayout.topAspect, accuracy: 0.01, name)
      XCTAssertTrue(area.contains(t), "\(name) top \(t)")
    }
    if let b = l.bottom {
      XCTAssertEqual(b.width / b.height, CtrScreenLayout.bottomAspect, accuracy: 0.01, name)
      XCTAssertTrue(area.contains(b), "\(name) bottom \(b)")
      for (c, r) in l.controls {
        XCTAssertFalse(r.intersects(b.insetBy(dx: 1, dy: 1)), "\(name): \(c) covers the bottom screen")
      }
      XCTAssertGreaterThanOrEqual(b.width, 160, "\(name): bottom screen too small to touch")
    }
    if !overlay, let t = l.top, let b = l.bottom { XCTAssertFalse(t.intersects(b.insetBy(dx: 1, dy: 1)), "\(name) screens overlap") }
    for (c, r) in l.controls { XCTAssertTrue(area.contains(r), "\(name): \(c) clipped \(r)") }
    XCTAssertNotNil(l.controls[.home], "\(name): no menu button")
  }

  func testPortraitEveryDevice() {
    for d in devices {
      for swap in [false, true] {
        let l = CtrScreenLayout.compute(size: d.0, safe: d.1, mode: .sideBySide, swap: swap, isPad: d.2)
        check(l, size: d.0, safe: d.1, "portrait \(d.0) swap \(swap)")
        XCTAssertNotNil(l.top)
        XCTAssertFalse(l.controlsOverTop)
        // the controls sit under the screens
        let screens = max(l.top!.maxY, l.bottom!.maxY)
        XCTAssertGreaterThanOrEqual(l.controls[.circlePad]!.minY, screens - 0.5, "\(d.0)")
      }
    }
  }

  func testLandscapeEveryModeAndDevice() {
    for d in devices {
      let (size, safe) = landscape(d)
      for mode in CtrLayoutMode.allCases {
        for swap in [false, true] {
          for shown in [false, true] {
            let l = CtrScreenLayout.compute(size: size, safe: safe, mode: mode, swap: swap, bottomShown: shown, isPad: d.2)
            // Top only: the bottom screen opens over the top one on purpose.
            check(l, size: size, safe: safe, "\(mode) \(size) swap \(swap) shown \(shown)", overlay: mode == .topOnly)
            if mode == .topOnly {
              XCTAssertEqual(l.bottom != nil, shown)
              XCTAssertNotNil(l.controls[.showBottom])
            } else {
              XCTAssertNotNil(l.bottom)
            }
          }
        }
      }
    }
  }

  func testLargeTopIsLarger() {
    let size = CGSize(width: 874, height: 402), safe = CtrScreenLayout.Safe(top: 0, left: 62, bottom: 21, right: 62)
    let side = CtrScreenLayout.compute(size: size, safe: safe, mode: .sideBySide, swap: false, isPad: false)
    let large = CtrScreenLayout.compute(size: size, safe: safe, mode: .largeTop, swap: false, isPad: false)
    XCTAssertGreaterThan(large.top!.width, side.top!.width * 1.3)
    XCTAssertLessThan(large.bottom!.width, large.top!.width)
  }

  func testExternalDisplayLeavesOnlyTheBottomScreen() {
    for d in devices {
      for (size, safe) in [(d.0, d.1), landscape(d)] {
        let l = CtrScreenLayout.compute(size: size, safe: safe, mode: .largeTop, swap: false, external: true, isPad: d.2)
        XCTAssertNil(l.top)
        check(l, size: size, safe: safe, "external \(size)")
      }
    }
  }

  func testExternalDisplayShowsTheTopScreenLargeAndCentred() {
    for size in [CGSize(width: 1920, height: 1080), CGSize(width: 1280, height: 720), CGSize(width: 1024, height: 768)] {
      let r = CtrScreenLayout.externalTop(in: size)
      XCTAssertEqual(r.width / r.height, CtrScreenLayout.topAspect, accuracy: 0.001)
      XCTAssertTrue(r.width == size.width || r.height == size.height, "\(size): \(r) not as large as it fits")
      XCTAssertEqual(r.midX, size.width / 2, accuracy: 0.001)
      XCTAssertEqual(r.midY, size.height / 2, accuracy: 0.001)
    }
    XCTAssertEqual(CtrScreenLayout.externalTop(in: .zero), .zero)
  }

  func testFoldableHingeKeepsEachScreenOnOneSide() {
    // iPhone Duo open: upright it has a sideways hinge (the 3DS's own shape), turned it has an upright one.
    let open = CGSize(width: 669, height: 951)
    let cases: [(CGSize, CtrScreenLayout.Safe, CGRect)] = [
      (open, .init(top: 59, left: 0, bottom: 34, right: 0), CGRect(x: 0, y: 466, width: 669, height: 20)),
      (CGSize(width: open.height, height: open.width), .init(top: 0, left: 59, bottom: 21, right: 59),
       CGRect(x: 466, y: 0, width: 20, height: 669)),
    ]
    for (size, safe, hinge) in cases {
      for swap in [false, true] {
        for external in [false, true] {
          let name = "hinge \(size) swap \(swap) external \(external)"
          let l = CtrScreenLayout.compute(size: size, safe: safe, mode: .largeTop, swap: swap, external: external,
                                          isPad: false, division: hinge)
          check(l, size: size, safe: safe, name)
          XCTAssertEqual(l.top == nil, external, name)
          XCTAssertNotNil(l.bottom, name)
          for r in [l.top, l.bottom].compactMap({ $0 }) { XCTAssertFalse(r.intersects(hinge), "\(name): screen \(r) on the hinge") }
          for (c, r) in l.controls { XCTAssertFalse(r.intersects(hinge), "\(name): \(c) on the hinge") }
          if let t = l.top, let b = l.bottom {
            let upright = hinge.height > hinge.width
            let first = swap ? b : t, second = swap ? t : b
            if upright { XCTAssertLessThan(first.maxX, second.minX, name) } else { XCTAssertLessThan(first.maxY, second.minY, name) }
          }
        }
      }
    }
    // a hinge off the screen leaves the usual layout
    let size = CGSize(width: 669, height: 951), safe = CtrScreenLayout.Safe(top: 59, left: 0, bottom: 34, right: 0)
    XCTAssertEqual(CtrScreenLayout.compute(size: size, safe: safe, mode: .sideBySide, swap: false, isPad: false),
                   CtrScreenLayout.compute(size: size, safe: safe, mode: .sideBySide, swap: false, isPad: false,
                                           division: CGRect(x: 0, y: 1200, width: 669, height: 20)))
  }

  func testTouchMapsCornersAndRejectsOutside() {
    let size = CGSize(width: 333, height: 249.75)
    XCTAssertEqual(CtrScreenLayout.touch(.zero, in: size), CGPoint(x: 0, y: 0))
    XCTAssertEqual(CtrScreenLayout.touch(CGPoint(x: 333, y: 249.75), in: size), CGPoint(x: 1, y: 1))
    let mid = CtrScreenLayout.touch(CGPoint(x: 166.5, y: 124.875), in: size)!
    XCTAssertEqual(mid.x, 0.5, accuracy: 1e-9)
    XCTAssertEqual(mid.y, 0.5, accuracy: 1e-9)
    XCTAssertNil(CtrScreenLayout.touch(CGPoint(x: -1, y: 5), in: size))
    XCTAssertNil(CtrScreenLayout.touch(CGPoint(x: 5, y: 251), in: size))
    XCTAssertNil(CtrScreenLayout.touch(.zero, in: .zero))
  }

  func testEditsMoveAndResizeControls() {
    let size = CGSize(width: 402, height: 874), safe = CtrScreenLayout.Safe(top: 62, left: 0, bottom: 34, right: 0)
    let base = CtrScreenLayout.compute(size: size, safe: safe, mode: .sideBySide, swap: false, isPad: false)
    var edits = CtrLayoutEdits()
    edits.controls[CtrControl.faceButtons.rawValue] = .init(dx: -0.02, dy: 0.01, scale: 1.2)
    let edited = base.applying(edits, size: size, safe: safe)
    let a = base.controls[.faceButtons]!, b = edited.controls[.faceButtons]!
    XCTAssertEqual(b.width, a.width * 1.2, accuracy: 0.01)
    XCTAssertEqual(b.midX, a.midX - 0.02 * size.width, accuracy: 0.01)
    XCTAssertEqual(b.midY, a.midY + 0.01 * size.height, accuracy: 0.01)
    XCTAssertEqual(edited.controls[.dpad], base.controls[.dpad])
  }

  func testEditsNeverCoverTheBottomScreenOrLeaveTheScreen() {
    for d in devices {
      for (size, safe) in [(d.0, d.1), landscape(d)] {
        let base = CtrScreenLayout.compute(size: size, safe: safe, mode: .sideBySide, swap: false, isPad: d.2)
        guard let bottom = base.bottom else { continue }
        for c in base.controls.keys {
          let r = base.controls[c]!
          var onto = CtrLayoutEdits(), off = CtrLayoutEdits()
          onto.controls[c.rawValue] = .init(dx: (bottom.midX - r.midX) / size.width, dy: (bottom.midY - r.midY) / size.height)
          off.controls[c.rawValue] = .init(dx: 2, dy: 0)
          XCTAssertEqual(base.applying(onto, size: size, safe: safe).controls[c], r, "\(c) moved onto the bottom screen")
          XCTAssertEqual(base.applying(off, size: size, safe: safe).controls[c], r, "\(c) moved off the screen")
        }
      }
    }
  }

  func testFaceButtonsMatchTheControllersLettersByDefault() {
    let map = CtrButtonMap()
    XCTAssertEqual(map.button(for: .a, nintendo: false), .south)
    XCTAssertEqual(map.button(for: .b, nintendo: false), .east)
    XCTAssertEqual(map.button(for: .x, nintendo: false), .west)
    XCTAssertEqual(map.button(for: .y, nintendo: false), .north)
    XCTAssertEqual(map.button(for: .a, nintendo: true), .east, "a Nintendo controller's A already sits on the right")
    XCTAssertEqual(map.button(for: .l, nintendo: false), .l1)
  }

  func testFaceButtonsCanUseTheThreeDSPlaces() {
    var map = CtrButtonMap()
    map.matchLetters = false
    XCTAssertEqual(map.button(for: .a, nintendo: false), .east)
    XCTAssertEqual(map.button(for: .b, nintendo: false), .south)
    map.buttons[CtrKey.a.rawValue] = .r2
    XCTAssertEqual(map.button(for: .a, nintendo: false), .r2, "a button the player chose wins")
  }
}
#endif
