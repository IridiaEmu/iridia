// SPDX-License-Identifier: GPL-2.0-or-later

#if os(iOS)
import GCControlsCore
import GCControlsUI
import XCTest

@testable import Iridia

/// The portrait controller background: one choice per console, saved, with defaults for anyone who never chose.
@MainActor
final class PadBackdropTests: XCTestCase {
  private var suiteName: String!
  private var defaults: UserDefaults!

  override func setUp() {
    super.setUp()
    suiteName = "PadBackdropTests-\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: suiteName)
  }

  override func tearDown() {
    defaults.removePersistentDomain(forName: suiteName)
    super.tearDown()
  }

  func testDefaultsPerConsole() {
    XCTAssertEqual(PadBackdrop.choice(for: .gameCube, defaults: defaults), .purple)
    XCTAssertEqual(PadBackdrop.choice(for: .wii, defaults: defaults), .white)
    XCTAssertEqual(PadBackdrop.choice(for: .wiiU, defaults: defaults), .black)
  }

  func testSavedChoiceIsKeptPerConsole() {
    PadBackdrop.set(.black, for: .wii, defaults: defaults)
    PadBackdrop.set(.white, for: .wiiU, defaults: defaults)
    let reopened = UserDefaults(suiteName: suiteName)!
    XCTAssertEqual(PadBackdrop.choice(for: .wii, defaults: reopened), .black)
    XCTAssertEqual(PadBackdrop.choice(for: .wiiU, defaults: reopened), .white)
    XCTAssertEqual(PadBackdrop.choice(for: .gameCube, defaults: reopened), .purple)
  }

  /// Settings from 1.2 or 1.2.5 have no background key: every console gets its default.
  func testUpgradeWithoutSavedValueGivesDefaults() {
    defaults.set(true, forKey: "bug_report_notice_seen_v1")
    defaults.set(3, forKey: "iridia_wii_controls_default")
    defaults.set("unknown", forKey: PadBackdrop.Console.wiiU.key)
    XCTAssertEqual(PadBackdrop.choice(for: .gameCube, defaults: defaults), .purple)
    XCTAssertEqual(PadBackdrop.choice(for: .wii, defaults: defaults), .white)
    XCTAssertEqual(PadBackdrop.choice(for: .wiiU, defaults: defaults), .black, "an unreadable value falls back to the default")
  }

  func testKeysAreDistinct() {
    XCTAssertEqual(Set(PadBackdrop.Console.allCases.map(\.key)).count, PadBackdrop.Console.allCases.count)
  }

  /// GameCube purple draws the skin's own shell, untouched; the other choices use the shared styles.
  func testBackgroundChosenForEachConsole() {
    XCTAssertNil(PadBackdrop.gameCubeShellStyle(defaults: defaults))
    XCTAssertEqual(PadBackdrop.choice(for: .wii, defaults: defaults).style, .white)
    XCTAssertEqual(PadBackdrop.choice(for: .wiiU, defaults: defaults).style, .black)
    PadBackdrop.set(.white, for: .gameCube, defaults: defaults)
    XCTAssertEqual(PadBackdrop.gameCubeShellStyle(defaults: defaults), .white)
    XCTAssertEqual(ShellStyle.purple, ShellStyle(palette: BuiltinSkins.default.palette))
  }

  func testShellIsRenderedOnceAndSized() {
    let size = CGSize(width: 393, height: 426)
    let wells: [(SkinShape, CGRect)] = [(.circle, CGRect(x: 40, y: 60, width: 60, height: 60))]
    let a = PadShell.image(size: size, scale: 2, wells: wells, style: .white)
    let b = PadShell.image(size: size, scale: 2, wells: wells, style: .white)
    XCTAssertTrue(a === b, "same size, style and controls reuse the image")
    XCTAssertEqual(a.size, size)
    XCTAssertFalse(a === PadShell.image(size: size, scale: 2, wells: wells, style: .black))
  }

  /// The Wii U shell's recesses sit where the portrait controls are drawn: on screen, inside the shell.
  func testWiiUWellsAreBelowThePictures() {
    for size in [CGSize(width: 320, height: 568), CGSize(width: 393, height: 852), CGSize(width: 1024, height: 1366)] {
      let bottom = size.height * 0.4
      let wells = WiiUTouchControls.portraitWells(size: size, pictureBottom: bottom)
      let shellTop = WiiUTouchControls.portraitShellTop(size: size, pictureBottom: bottom)
      XCTAssertGreaterThanOrEqual(shellTop, bottom)
      XCTAssertTrue(wells.count == 11 || wells.count == 14, "\(size)")
      for (_, r) in wells {
        XCTAssertGreaterThanOrEqual(r.minY, shellTop, "\(size)")
        XCTAssertLessThanOrEqual(r.maxY, size.height, "\(size)")
        XCTAssertGreaterThanOrEqual(r.minX, 0, "\(size)")
        XCTAssertLessThanOrEqual(r.maxX, size.width, "\(size)")
      }
    }
  }
}
#endif
