// SPDX-License-Identifier: GPL-2.0-or-later
//
// gc-emu: the external display's waiting screen uses Iridia wording, translated in every language.

import UIKit
import XCTest
@testable import Iridia

final class ExternalDisplayTextTests: XCTestCase {
  private func labels(in view: UIView) -> [UILabel] {
    view.subviews.flatMap { ($0 as? UILabel).map { [$0] } ?? [] } + view.subviews.flatMap { labels(in: $0) }
  }

  @MainActor func testWaitingScreenText() throws {
    let vc = try XCTUnwrap(UIStoryboard(name: "ExternalDisplay", bundle: nil).instantiateInitialViewController())
    vc.loadViewIfNeeded()
    let texts = labels(in: vc.view).compactMap(\.text)
    XCTAssertTrue(texts.contains(L("Iridia is waiting for a game to start.")), "\(texts)")
    XCTAssertFalse(texts.contains { $0.localizedCaseInsensitiveContains("dolphin") }, "\(texts)")
  }

  func testTranslatedInEveryLanguage() throws {
    let bundle = Bundle(for: MainDisplaySceneDelegate.self)
    for lang in ["de", "es", "fr", "it", "ja", "ko", "pt-BR", "zh-Hans", "zh-Hant"] {
      let path = try XCTUnwrap(bundle.path(forResource: "Core", ofType: "strings", inDirectory: nil, forLocalization: lang), lang)
      let table = try XCTUnwrap(NSDictionary(contentsOfFile: path) as? [String: String], lang)
      for key in ["Iridia is waiting for a game to start.", "External Display"] {
        let value = try XCTUnwrap(table[key], "\(lang): \(key)")
        XCTAssertNotEqual(value, key, "\(lang): \(key)")
      }
    }
  }
}
