// SPDX-License-Identifier: GPL-2.0-or-later

#if os(iOS)
import XCTest
@testable import Iridia

final class ReviewPromptTests: XCTestCase {
  private func ask(played: TimeInterval = 700, unlocked: Bool = true, benchmarking: Bool = false,
                   version: String = "1.2.8", asked: String? = nil) -> Bool {
    ReviewPrompt.shouldAsk(played: played, unlocked: unlocked, benchmarking: benchmarking, version: version,
                           askedVersion: asked)
  }

  func testAsksPaidPlayerAfterTenMinutes() { XCTAssertTrue(ask()) }
  func testNeverAsksFreePlayers() { XCTAssertFalse(ask(unlocked: false)) }
  func testShortSessionDoesNotCount() { XCTAssertFalse(ask(played: 599)) }
  func testOncePerVersion() {
    XCTAssertFalse(ask(asked: "1.2.8"))
    XCTAssertTrue(ask(version: "1.2.9", asked: "1.2.8"))
  }
  func testNotDuringBenchmarks() { XCTAssertFalse(ask(benchmarking: true)) }
}
#endif
