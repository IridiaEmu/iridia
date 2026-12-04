// SPDX-License-Identifier: GPL-2.0-or-later

#if os(iOS)
import XCTest

@testable import Iridia

final class BugReportTests: XCTestCase {
  func testReportPutsWhatHappenedFirstAndEndsWithTheDevice() {
    let text = BugReport.report(what: "Froze on the title", console: .wiiU, game: "Breath of the Wild")
    let lines = text.components(separatedBy: "\n")
    XCTAssertEqual(lines[1], "Froze on the title")
    XCTAssertTrue(lines.contains { $0.hasSuffix(": Wii U") })
    XCTAssertTrue(lines.contains { $0.hasSuffix(": Breath of the Wild") })
    XCTAssertTrue(text.hasSuffix(BugReport.deviceLines))
  }

  func testReportLeavesOutConsoleAndGameWhenNotGiven() {
    let text = BugReport.report(what: "Settings crash", console: .none, game: "")
    XCTAssertFalse(text.contains(L("Console") + ":"))
    XCTAssertFalse(text.contains(L("Game") + ":"))
  }

  func testMailURLCarriesTheReport() throws {
    let url = try XCTUnwrap(BugReport.mailURL(body: "line one\nline two"))
    let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
    XCTAssertEqual(url.scheme, "mailto")
    XCTAssertEqual(items.first { $0.name == "body" }?.value, "line one\nline two")
  }
}
#endif
