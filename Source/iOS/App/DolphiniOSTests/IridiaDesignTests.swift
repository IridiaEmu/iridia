// Copyright 2026 DolphiniOS Project
// SPDX-License-Identifier: GPL-2.0-or-later

import SwiftUI
import UIKit
import XCTest

@testable import Iridia

final class IridiaDesignTests: XCTestCase {
  func test_sixTypeRoles() {
    XCTAssertEqual(IridiaDesign.TypeRole.allCases, [.title, .section, .nav, .body, .detail, .tag])
  }

  func test_displayFaceIsRegistered() {
    XCTAssertTrue(UIFont.familyNames.contains(IridiaDesign.DisplayFace.family),
                  "UIAppFonts did not register \(IridiaDesign.DisplayFace.family)")
    XCTAssertNotNil(UIFont(name: IridiaDesign.DisplayFace.postScriptName(bold: false), size: 12))
    XCTAssertNotNil(UIFont(name: IridiaDesign.DisplayFace.postScriptName(bold: true), size: 12))
    XCTAssertTrue(IridiaDesign.DisplayFace.isAvailable)
  }

  func test_typeTable_matchesSpec() {
    // (tvOS pt, iPad pt). tvOS is the quieter ramp; iPad stays on spec §2.1.
    let expected: [IridiaDesign.TypeRole: (CGFloat, CGFloat)] = [
      .title: (34, 34), .section: (24, 20), .nav: (22, 17), .body: (21, 17), .detail: (17, 13), .tag: (16, 12),
    ]
    for role in IridiaDesign.TypeRole.allCases {
      let spec = IridiaDesign.TypeSpec.of(role)
      XCTAssertEqual(spec.tvSize, expected[role]!.0, "\(role) tvOS size")
      XCTAssertEqual(spec.padSize, expected[role]!.1, "\(role) iPad size")
    }
    XCTAssertTrue(IridiaDesign.TypeSpec.of(.section).uppercase)
    XCTAssertTrue(IridiaDesign.TypeSpec.of(.nav).uppercase)
    XCTAssertTrue(IridiaDesign.TypeSpec.of(.tag).uppercase)
    XCTAssertFalse(IridiaDesign.TypeSpec.of(.body).uppercase)
    XCTAssertEqual(IridiaDesign.TypeSpec.of(.section).tracking, 1.5)
    XCTAssertEqual(IridiaDesign.TypeSpec.of(.nav).tracking, 1.2)
    XCTAssertEqual(IridiaDesign.TypeSpec.of(.tag).tracking, 0.5)
  }

  func test_scaleRadiiLines() {
    XCTAssertEqual(IridiaDesign.Spacing.allCases.map(\.rawValue), [4, 8, 12, 16, 24, 40, 80])
    XCTAssertEqual(IridiaDesign.Radius.allCases.map(\.rawValue), [16, 10]) // plus Capsule()
    XCTAssertEqual(IridiaDesign.Line.allCases.map(\.rawValue), [1, 4])
  }

  /// The menu kit's values carried over unchanged from MenuTheme; step 2 restyles them.
  func test_menuKitValues_unchangedFromMenuTheme() {
    let iridia = IridiaDesign.standard
    XCTAssertEqual(iridia.cornerRadius, 16)
    XCTAssertEqual(iridia.focusRingWidth, 4)
    XCTAssertEqual(iridia.focusScale, 1.06)
    XCTAssertEqual(iridia.tileMinHeight, 96) // iOS column; tvOS is 180
    XCTAssertEqual(iridia.shelfHeight, 56) // iOS column; tvOS is 80
  }

  func test_colorRoles_matchSpecHex() {
    let light = UITraitCollection(userInterfaceStyle: .light)
    let dark = UITraitCollection(userInterfaceStyle: .dark)
    XCTAssertEqual(Self.rgba(IridiaDesign.uiColor(.accent), light), [0x3F, 0x56, 0xA4, 255])
    XCTAssertEqual(Self.rgba(IridiaDesign.uiColor(.accent), dark), [0x8E, 0xC5, 0xF9, 255])
    XCTAssertEqual(Self.rgba(IridiaDesign.uiColor(.textPrimary), light), [0x0A, 0x0F, 0x26, 255])
    XCTAssertEqual(Self.rgba(IridiaDesign.uiColor(.textPrimary), dark), [0xFF, 0xFF, 0xFF, 255])
    XCTAssertEqual(IridiaDesign.roomStops.map { Self.rgba($0, light) },
                   [[0xE6, 0xED, 0xFA, 255], [0xD6, 0xE3, 0xFA, 255], [0xF5, 0xF7, 0xFF, 255]])
    XCTAssertEqual(IridiaDesign.roomStops.map { Self.rgba($0, dark) },
                   [[0x14, 0x1F, 0x38, 255], [0x0A, 0x0F, 0x26, 255], [0x00, 0x00, 0x00, 255]])
  }

  /// Spec §4.4 with Correction 1. Each text tier, composited over each background, against its
  /// floor: 4.5:1 for body/detail/tag text, 3:1 for section/title (large) and tertiary (chevrons,
  /// disabled). Backgrounds are the three room stops and rowSurface over each stop, in both
  /// appearances.
  func test_contrast_meetsWCAG_AA_inBothAppearances() {
    let tiers: [(IridiaColorRole, Double)] = [
      (.textPrimary, 4.5), (.textSecondary, 4.5), (.accent, 4.5), (.textTertiary, 3.0),
    ]
    for style in [UIUserInterfaceStyle.light, .dark] {
      let traits = UITraitCollection(userInterfaceStyle: style)
      let surface = IridiaDesign.uiColor(.rowSurface).resolvedColor(with: traits)
      for stop in IridiaDesign.roomStops.map({ $0.resolvedColor(with: traits) }) {
        for background in [stop, Self.over(surface, stop)] {
          for (role, floor) in tiers {
            let text = Self.over(IridiaDesign.uiColor(role).resolvedColor(with: traits), background)
            let ratio = Self.contrast(text, background)
            XCTAssertGreaterThanOrEqual(ratio, floor, "\(role) in \(style == .dark ? "dark" : "light") = \(ratio)")
          }
        }
      }
    }
  }

  // MARK: Helpers

  private static func rgba(_ color: UIColor, _ traits: UITraitCollection) -> [Int] {
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    color.resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
    return [r, g, b, a].map { Int(($0 * 255).rounded()) }
  }

  /// `top` alpha-composited over opaque `bottom`.
  private static func over(_ top: UIColor, _ bottom: UIColor) -> UIColor {
    var tr: CGFloat = 0, tg: CGFloat = 0, tb: CGFloat = 0, ta: CGFloat = 0
    var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
    top.getRed(&tr, green: &tg, blue: &tb, alpha: &ta)
    bottom.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
    return UIColor(red: tr * ta + br * (1 - ta), green: tg * ta + bg * (1 - ta), blue: tb * ta + bb * (1 - ta), alpha: 1)
  }

  private static func luminance(_ color: UIColor) -> Double {
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    color.getRed(&r, green: &g, blue: &b, alpha: &a)
    func lin(_ c: CGFloat) -> Double { let c = Double(c); return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
    return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
  }

  private static func contrast(_ a: UIColor, _ b: UIColor) -> Double {
    let (la, lb) = (luminance(a), luminance(b))
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
  }
}
