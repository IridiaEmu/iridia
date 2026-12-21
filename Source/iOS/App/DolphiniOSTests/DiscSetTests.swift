// SPDX-License-Identifier: GPL-2.0-or-later

import XCTest
@testable import Iridia

final class DiscSetTests: XCTestCase {
  private struct Disc: DiscEntry, Equatable {
    var gameID: String
    var discNumber: Int
    var filePath: String
    var platform: Int = 0
  }

  private let disc1 = Disc(gameID: "GBIE08", discNumber: 0, filePath: "/Games/Resident Evil (Disc 1).rvz")
  private let disc2 = Disc(gameID: "GBIE08", discNumber: 1, filePath: "/Games/Resident Evil (Disc 2).rvz")
  private let other = Disc(gameID: "GALE01", discNumber: 0, filePath: "/Games/Melee.iso")

  func testFindsTheOtherDiscsInDiscOrder() {
    let library = [other, disc2, disc1]
    XCTAssertEqual(DiscSet.discs(of: disc1, in: library), [disc1, disc2])
    XCTAssertEqual(DiscSet.discs(of: disc2, in: library), [disc1, disc2])
    XCTAssertEqual(DiscSet.discs(of: other, in: library), [other])
  }

  func testBootOrderStartsWithTheChosenDiscAndWraps() {
    let three = Disc(gameID: "GBIE08", discNumber: 2, filePath: "/Games/RE 3.iso")
    let discs = [disc1, disc2, three]
    XCTAssertEqual(DiscSet.bootOrder(for: disc1, discs: discs), [disc1.filePath, disc2.filePath, three.filePath])
    XCTAssertEqual(DiscSet.bootOrder(for: disc2, discs: discs), [disc2.filePath, three.filePath, disc1.filePath])
    XCTAssertEqual(DiscSet.bootOrder(for: other, discs: [other]), [other.filePath])
  }

  func testOneCopyPerDiscNumberAndTheBootedCopyWins() {
    let copy = Disc(gameID: "GBIE08", discNumber: 0, filePath: "/Games/Resident Evil (Disc 1).iso")
    XCTAssertEqual(DiscSet.discs(of: disc2, in: [disc1, copy, disc2]), [disc1, disc2])
    XCTAssertEqual(DiscSet.discs(of: copy, in: [disc1, copy, disc2]), [copy, disc2])
  }

  func testOnlyDiscsOfTheSameConsoleAndARealIDMatch() {
    let wiiSameID = Disc(gameID: "GBIE08", discNumber: 1, filePath: "/Games/odd.wbfs", platform: 2)
    let homebrew = Disc(gameID: "", discNumber: 0, filePath: "/Games/a.dol", platform: 4)
    let homebrew2 = Disc(gameID: "", discNumber: 1, filePath: "/Games/b.dol", platform: 4)
    XCTAssertEqual(DiscSet.discs(of: disc1, in: [disc1, wiiSameID]), [disc1])
    XCTAssertEqual(DiscSet.discs(of: homebrew, in: [homebrew, homebrew2]), [homebrew])
  }

  func testLabelsOnlyGamesWithMoreThanOneDisc() {
    XCTAssertEqual(DiscSet.label(for: disc1, in: [disc1, disc2]), String(format: L("Disc %d"), 1))
    XCTAssertEqual(DiscSet.label(for: disc2, in: [disc1, disc2]), String(format: L("Disc %d"), 2))
    XCTAssertNil(DiscSet.label(for: disc1, in: [disc1, other]))
    // A lone second disc still says which disc it is.
    XCTAssertEqual(DiscSet.label(for: disc2, in: [disc2]), String(format: L("Disc %d"), 2))
  }

  func testRemembersTheLastDiscByStablePath() throws {
    let defaults = try XCTUnwrap(UserDefaults(suiteName: "DiscSetTests"))
    defaults.removePersistentDomain(forName: "DiscSetTests")
    let docs = "/var/mobile/Containers/Data/Application/AAA/Documents/Games/"
    let a = Disc(gameID: "GBIE08", discNumber: 0, filePath: docs + "RE1.iso")
    let b = Disc(gameID: "GBIE08", discNumber: 1, filePath: docs + "RE2.iso")
    XCTAssertNil(DiscSet.lastPlayedDisc(of: [a, b], in: defaults))
    defaults.set(["GBIE08": "Documents/Games/RE2.iso"], forKey: DiscSet.lastDiscKey)
    // After an update the app's folder moves; the disc is still found.
    let moved = docs.replacingOccurrences(of: "AAA", with: "BBB")
    let a2 = Disc(gameID: "GBIE08", discNumber: 0, filePath: moved + "RE1.iso")
    let b2 = Disc(gameID: "GBIE08", discNumber: 1, filePath: moved + "RE2.iso")
    XCTAssertEqual(DiscSet.lastPlayedDisc(of: [a2, b2], in: defaults), b2)
  }

  func testStateFilesSayWhichDiscTheyWereMadeOn() throws {
    let dir = FileManager.default.temporaryDirectory
    func state(_ spare: [UInt8]) throws -> String {
      var header = [UInt8](repeating: 0, count: 24)
      header.replaceSubrange(0..<6, with: Array("GBIE08".utf8))
      header.replaceSubrange(6..<8, with: spare)
      let url = dir.appendingPathComponent(UUID().uuidString + ".s01")
      try Data(header).write(to: url)
      return url.path
    }
    XCTAssertEqual(TVEmulationBridge.discNumberOfState(atPath: try state([UInt8(ascii: "D"), 1])), 1)
    XCTAssertEqual(TVEmulationBridge.discNumberOfState(atPath: try state([UInt8(ascii: "D"), 0])), 0)
    XCTAssertEqual(TVEmulationBridge.discNumberOfState(atPath: try state([0, 0])), -1)
    XCTAssertEqual(TVEmulationBridge.discNumberOfState(atPath: dir.appendingPathComponent("missing.s01").path), -1)
  }
}
