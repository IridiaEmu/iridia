// SPDX-License-Identifier: GPL-2.0-or-later

#if os(iOS)
import IridiaStore
import XCTest

@testable import Iridia

/// Every console tab describes the unlock with the same shared text, in all 10 languages, and a player who
/// bought the full version never gets a free play timer or lock.
@MainActor
final class UnlockTextTests: XCTestCase {
  private static let languages = ["en", "de", "fr", "es", "pt-BR", "it", "ja", "ko", "zh-Hans", "zh-Hant"]

  /// The English keys of every string that explains unlocking or free play.
  private static var keys: [String] {
    [UnlockText.summary, UnlockText.freePlay, UnlockText.unlockedFooter, UnlockText.timeUpTitle,
     "Free play: %1$@ left on %2$@.",
     "1 minute of free play left on %@", "Free play on %1$@ is back in %2$@.", "Free play is back in %@",
     "You've used the 15 free minutes on %@.", "Your progress is saved.",
     "The game is paused. Quitting keeps everything the game has saved.", "Free play left: %@",
     "Time in the pause menu doesn't count.",
     "Time in the pause menu doesn't count, and you'll get a warning a minute before the time runs out.",
     "When the time runs out, your progress is saved.", "Free play"]
      + UnlockText.benefits.map(\.1)
  }

  private func table(_ language: String) throws -> [String: String] {
    let path = try XCTUnwrap(Bundle.main.path(forResource: "Core", ofType: "strings", inDirectory: nil, forLocalization: language),
                             "no Core.strings for \(language)")
    return try XCTUnwrap(NSDictionary(contentsOfFile: path) as? [String: String])
  }

  func testSharedTextIsTranslatedEverywhere() throws {
    for language in Self.languages {
      let strings = try table(language)
      for key in Self.keys {
        let value = try XCTUnwrap(strings[key], "\(language) is missing \(key)")
        XCTAssertFalse(value.isEmpty, "\(language): \(key)")
        if language != "en", key != "Free play" {
          XCTAssertNotEqual(value, key, "\(language) still has English for \(key)")
        }
      }
    }
  }

  func testNoTrialWording() throws {
    let banned = ["trial", "before you buy", "test how well", "vor dem kauf", "avant d'acheter", "antes de comprar",
                  "prima di acquistare", "購入する前", "구입 전", "购买前", "購買前", "试玩", "試玩", "essai", "one free session per game", "session", "sitzung", "sesión", "sessão",
                  "sessione", "セッション", "세션", "次计时", "次計時"]
    for language in Self.languages {
      let strings = try table(language)
      for key in Self.keys {
        let value = (strings[key] ?? "").lowercased()
        for word in banned { XCTAssertFalse(value.contains(word), "\(language): \(value)") }
      }
    }
  }

  func testFreePlayIsExplainedAsSeeingHowIridiaRuns() {
    XCTAssertEqual(UnlockText.freePlay,
                   "Each console gets 15 free minutes every 24 hours, so you can see how Iridia runs on your device.")
    XCTAssertEqual(UnlockText.started(left: 600, on: .wii), "Free play: 10 min left on Wii.")
    XCTAssertTrue(UnlockText.summary.contains("no limits"))
    XCTAssertTrue(UnlockText.summary.contains("every console Iridia adds later"))
  }

  /// Every format key has the same placeholders in every language.
  func testPlaceholdersMatch() throws {
    let formats = keys(containing: "%")
    for language in Self.languages {
      let strings = try table(language)
      for key in formats {
        let value = try XCTUnwrap(strings[key], "\(language) is missing \(key)")
        XCTAssertEqual(placeholders(value), placeholders(key), "\(language): \(value)")
      }
    }
  }

  private func keys(containing text: String) -> [String] { Self.keys.filter { $0.contains(text) } }

  private func placeholders(_ s: String) -> [String] {
    let regex = try! NSRegularExpression(pattern: "%(\\d\\$)?@")
    return regex.matches(in: s, range: NSRange(s.startIndex..., in: s)).map { String(s[Range($0.range, in: s)!]) }.sorted()
  }

  func testTimesFormat() {
    XCTAssertEqual(UnlockText.clock(754), "12:34")
    XCTAssertEqual(UnlockText.clock(0.2), "0:01")
    let long = UnlockText.duration(23 * 3600 + 12 * 60)
    XCTAssertTrue(long.contains("23") && long.contains("12"), long)
    XCTAssertTrue(UnlockText.duration(10).contains("1"), "never 0 minutes")
    XCTAssertFalse(UnlockText.duration(3 * 3600).contains("0"), "no empty minutes")
  }

  func testSentencesJoinWithoutASpaceAfterAFullWidthStop() {
    XCTAssertEqual(UnlockText.join("A.", "B."), "A. B.")
    XCTAssertEqual(UnlockText.join("遊べます。", "無料"), "遊べます。無料")
  }

  /// The GameCube, Wii and Wii U unlock screens and settings all use the shared text, not their own.
  func testEveryConsoleUsesTheSharedText() throws {
    let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    let files = ["Common/Swift/Iridia/UnlockView.swift", "Common/Swift/Wii/WiiScreens.swift", "Common/Swift/WiiU/WiiUScreens.swift"]
    for file in files {
      let source = try String(contentsOf: app.appendingPathComponent(file), encoding: .utf8)
      XCTAssertTrue(source.contains("UnlockText.summary"), file)
      XCTAssertTrue(source.contains("UnlockText.benefits"), file)
    }
    for file in ["Common/Swift/Iridia/GameCubeSettingsView.swift", "Common/Swift/Wii/WiiScreens.swift",
                 "Common/Swift/WiiU/WiiUScreens.swift", "Common/Swift/Iridia/FullVersionView.swift"] {
      let source = try String(contentsOf: app.appendingPathComponent(file), encoding: .utf8)
      XCTAssertTrue(source.contains("UnlockText.settingsFooter"), file)
      XCTAssertFalse(source.contains("session is over"), file)
    }
  }

  /// The App Review notes describe free play with the app's own sentence.
  func testReviewerNotesMatchTheApp() throws {
    let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let notes = try String(contentsOf: repo.appendingPathComponent("Store/APP_REVIEW_NOTES.md"), encoding: .utf8)
    XCTAssertTrue(notes.contains("15 minutes of free play every 24 hours"))
    XCTAssertTrue(notes.contains("so players can see how Iridia runs on their device"))
    XCTAssertFalse(notes.lowercased().contains("before you buy"))
    XCTAssertFalse(notes.lowercased().contains("test how well"))
  }

  // MARK: paid players

  private func setUnlocked(_ value: Bool?) {
    if let value { UserDefaults.standard.set(value, forKey: "iridiaUnlocked") } else {
      UserDefaults.standard.removeObject(forKey: "iridiaUnlocked")
    }
  }

  override func tearDown() {
    setUnlocked(nil)
    super.tearDown()
  }

  /// After a restart while offline, the saved purchase unlocks before StoreKit answers.
  func testSavedPurchaseUnlocksAtLaunch() {
    let defaults = UserDefaults(suiteName: "UnlockTextTests")!
    defaults.set(true, forKey: "iridia_full_version_unlocked")
    XCTAssertTrue(UnlockStore(defaults: defaults).isUnlocked)
    defaults.removePersistentDomain(forName: "UnlockTextTests")
  }

  private func ledger() -> FreePlayLedger { FreePlayLedger(storage: MemoryFreePlayStorage()) }

  func testPaidPlayerNeverGetsATimer() async throws {
    setUnlocked(true)
    let ledger = self.ledger()
    let gc = FreePlaySession(ledger: ledger)
    gc.begin(console: .gameCube)
    try await Task.sleep(for: .milliseconds(1500))
    XCTAssertFalse(gc.isActive)
    XCTAssertFalse(gc.showUnlock)
    XCTAssertNil(gc.left)
    #if canImport(IridiaCafeCore)
    let wiiU = WiiUFreePlaySession(ledger: ledger)
    wiiU.begin()
    try await Task.sleep(for: .milliseconds(1500))
    XCTAssertFalse(wiiU.isActive)
    XCTAssertNil(wiiU.toast)
    XCTAssertNil(wiiU.left)
    #endif
  }

  /// Even with every console's minutes used up, a paid player is never locked out.
  func testPaidPlayerIsNeverLocked() {
    let ledger = self.ledger()
    for console in FreePlayConsole.allCases { _ = ledger.play(16 * 60, on: console) }
    setUnlocked(false)
    for console in FreePlayConsole.allCases { XCTAssertNotNil(IridiaUnlock.lockedFor(console, in: ledger)) }
    setUnlocked(true)   // bought or restored
    for console in FreePlayConsole.allCases { XCTAssertNil(IridiaUnlock.lockedFor(console, in: ledger)) }
  }

  /// Bought or restored during a session: the timer stops within a second.
  func testRestoringStopsARunningSession() async throws {
    setUnlocked(false)
    let ledger = self.ledger()
    let gc = FreePlaySession(ledger: ledger)
    gc.begin(console: .gameCube)
    try await waitUntil { gc.isActive }
    setUnlocked(true)
    try await waitUntil { !gc.isActive }
    XCTAssertFalse(gc.showUnlock)
    #if canImport(IridiaCafeCore)
    setUnlocked(false)
    let wiiU = WiiUFreePlaySession(ledger: ledger)
    wiiU.begin()
    try await waitUntil { wiiU.isActive }
    setUnlocked(true)
    try await waitUntil { !wiiU.isActive }
    #endif
  }

  /// Leaving the game while the purchase check runs never starts a session afterwards.
  func testLeavingBeforeTheCheckStartsNothing() async throws {
    setUnlocked(false)
    let gc = FreePlaySession(ledger: self.ledger())
    gc.begin(console: .wii)
    gc.end()
    try await Task.sleep(for: .milliseconds(800))
    XCTAssertFalse(gc.isActive)
  }

  private func waitUntil(_ condition: () -> Bool, timeout: TimeInterval = 5) async throws {
    let end = Date().addingTimeInterval(timeout)
    while !condition() {
      if Date() > end { XCTFail("timed out"); return }
      try await Task.sleep(for: .milliseconds(100))
    }
  }
}
#endif
