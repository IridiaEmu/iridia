// SPDX-License-Identifier: GPL-2.0-or-later

#if os(iOS)
import IridiaStore
import XCTest

/// 15 free minutes per console, a 24-hour lock when they run out, and a clock the player can't wind.
@MainActor
final class FreePlayAllowanceTests: XCTestCase {
  /// A fake clock: `wall` is the device date, `mono` the monotonic clock, `boot` changes on restart.
  private var wall = Date(timeIntervalSince1970: 1_800_000_000)
  private var mono: TimeInterval = 1000
  private var boot = "boot-1"
  private var storage = MemoryFreePlayStorage()

  private func ledger() -> FreePlayLedger {
    FreePlayLedger(storage: storage) { [unowned self] in
      FreePlayClockReading(wall: wall, monotonic: mono, boot: boot)
    }
  }

  private func wait(_ seconds: TimeInterval) {
    wall += seconds
    mono += seconds
  }

  private func play(_ ledger: FreePlayLedger, _ seconds: Int, on console: FreePlayConsole) -> FreePlayRecord.PlayEvent? {
    var last: FreePlayRecord.PlayEvent?
    for _ in 0..<seconds {
      wait(1)
      if let event = ledger.play(1, on: console) { last = event }
    }
    return last
  }

  private func left(_ ledger: FreePlayLedger, _ console: FreePlayConsole) -> TimeInterval? {
    if case .available(let left) = ledger.state(console) { return left }
    return nil
  }

  private func backIn(_ ledger: FreePlayLedger, _ console: FreePlayConsole) -> TimeInterval? {
    if case .locked(let backIn) = ledger.state(console) { return backIn }
    return nil
  }

  private func runOut(_ ledger: FreePlayLedger, _ console: FreePlayConsole) {
    XCTAssertEqual(play(ledger, 15 * 60, on: console), .ranOut)
  }

  func testEachConsoleStartsWith15Minutes() {
    let ledger = self.ledger()
    for console in FreePlayConsole.allCases { XCTAssertEqual(left(ledger, console), 15 * 60) }
  }

  func test3DSHasItsOwnMinutes() {
    let ledger = self.ledger()
    runOut(ledger, .threeDS)
    XCTAssertNotNil(backIn(ledger, .threeDS))
    for console in FreePlayConsole.allCases where console != .threeDS { XCTAssertEqual(left(ledger, console), 15 * 60) }
    runOut(ledger, .wiiU)
    XCTAssertNotNil(backIn(ledger, .threeDS))
  }

  func testWarningOneMinuteBeforeTheEnd() {
    let ledger = self.ledger()
    XCTAssertNil(play(ledger, 13 * 60, on: .gameCube))
    XCTAssertEqual(play(ledger, 60, on: .gameCube), .warning)
    XCTAssertEqual(play(ledger, 60, on: .gameCube), .ranOut)
  }

  func testTimeAddsUpAcrossGamesAndLaunches() {
    var ledger = self.ledger()
    _ = play(ledger, 7 * 60, on: .gameCube)   // one game
    ledger.save(.gameCube)
    ledger = self.ledger()                     // quit and relaunch
    XCTAssertEqual(left(ledger, .gameCube), 8 * 60)
    _ = play(ledger, 8 * 60, on: .gameCube)    // another game
    XCTAssertNotNil(backIn(ledger, .gameCube))
  }

  func testRunningOutLocksFor24Hours() {
    let ledger = self.ledger()
    runOut(ledger, .wii)
    XCTAssertEqual(backIn(ledger, .wii), 24 * 3600)
    wait(48 * 60)
    XCTAssertEqual(backIn(ledger, .wii), 23 * 3600 + 12 * 60)
    XCTAssertNil(ledger.play(1, on: .wii), "no play counts while locked")
  }

  func testFresh15MinutesAfter24Hours() {
    let ledger = self.ledger()
    runOut(ledger, .wiiU)
    wait(24 * 3600 - 1)
    XCTAssertNotNil(backIn(ledger, .wiiU))
    wait(1)
    XCTAssertEqual(left(ledger, .wiiU), 15 * 60)
  }

  func testOneConsoleDoesNotAffectTheOthers() {
    let ledger = self.ledger()
    runOut(ledger, .gameCube)
    XCTAssertEqual(left(ledger, .wii), 15 * 60)
    XCTAssertEqual(left(ledger, .wiiU), 15 * 60)
    _ = play(ledger, 60, on: .wii)
    XCTAssertEqual(left(ledger, .wii), 14 * 60)
    XCTAssertEqual(left(ledger, .wiiU), 15 * 60)
  }

  /// The app's data is gone after a reinstall, but the Keychain storage isn't: the lock is still there.
  func testReinstallKeepsTheLock() {
    let ledger = self.ledger()
    runOut(ledger, .gameCube)
    wait(3600)
    ledger.save(.gameCube)
    XCTAssertEqual(backIn(self.ledger(), .gameCube), 23 * 3600)
  }

  func testRealKeychainSurvivesANewInstance() throws {
    let keychain = KeychainFreePlayStorage(service: "app.iridia.freeplay.tests")
    keychain.remove(.wii)
    defer { keychain.remove(.wii) }
    var record = FreePlayRecord()
    _ = record.play(5 * 60, rules: .standard)
    keychain.save(record, for: .wii)
    guard let loaded = KeychainFreePlayStorage(service: "app.iridia.freeplay.tests").load(.wii) else {
      throw XCTSkip("no Keychain access in this test run (unsigned build)")
    }
    XCTAssertEqual(loaded.used, 5 * 60)
  }

  func testDateBackwardsKeepsTheLockRunning() {
    let ledger = self.ledger()
    runOut(ledger, .gameCube)
    wait(3600)
    wall -= 30 * 24 * 3600   // date set back a month
    XCTAssertEqual(backIn(ledger, .gameCube), 23 * 3600)
    wait(60)
    XCTAssertEqual(backIn(ledger, .gameCube), 23 * 3600 - 60)
  }

  func testDateForwardDoesNotEndTheLock() {
    let ledger = self.ledger()
    runOut(ledger, .gameCube)
    wall += 2 * 24 * 3600   // date moved two days ahead
    XCTAssertEqual(backIn(ledger, .gameCube), 24 * 3600)
  }

  func testTimeZoneAndDaylightSavingDoNothing() {
    let ledger = self.ledger()
    runOut(ledger, .wii)
    wait(600)
    wall += 3600   // what the clock shows after a DST change or a flight (device time keeps UTC)
    XCTAssertEqual(backIn(ledger, .wii), 24 * 3600 - 600)
  }

  func testRestartOfflineCountsOnlyTheTimeSinceTheRestart() {
    let ledger = self.ledger()
    runOut(ledger, .wiiU)
    wait(3600)
    ledger.save(.wiiU)
    // Off for 5 hours, then on for 10 minutes, and the date moved two days ahead.
    boot = "boot-2"
    mono = 600
    wall += 5 * 3600 + 600 + 2 * 24 * 3600
    XCTAssertEqual(backIn(self.ledger(), .wiiU), 24 * 3600 - 3600 - 600)
  }

  func testRestartWithDateBackwardsCountsNothing() {
    let ledger = self.ledger()
    runOut(ledger, .wiiU)
    ledger.save(.wiiU)
    boot = "boot-2"
    mono = 600
    wall -= 3 * 3600
    XCTAssertEqual(backIn(self.ledger(), .wiiU), 24 * 3600)
  }

  func testTimeServerCountsTheTimeTheDeviceWasOff() {
    let real = wall
    var ledger = self.ledger()
    ledger.setServerTime(real)
    runOut(ledger, .gameCube)
    wait(3600)
    ledger.save(.gameCube)
    // Off for 20 hours, on for 5 minutes, then online.
    boot = "boot-2"
    mono = 300
    wall = real + 15 * 60 + 3600 + 20 * 3600 + 300
    ledger = self.ledger()
    XCTAssertEqual(backIn(ledger, .gameCube), 24 * 3600 - 3600 - 300)
    ledger.setServerTime(wall)
    XCTAssertEqual(backIn(ledger, .gameCube), 24 * 3600 - 3600 - 20 * 3600 - 300)
    wait(3 * 3600)
    XCTAssertEqual(left(ledger, .gameCube), 15 * 60)
  }

  func testTimeServerCantBeFooledByTheDeviceDate() {
    var ledger = self.ledger()
    ledger.setServerTime(wall)
    runOut(ledger, .wii)
    ledger.save(.wii)
    let realAfterLock = wall
    boot = "boot-2"
    mono = 60
    wall += 3 * 24 * 3600   // date pushed ahead; the server knows only a minute passed
    ledger = self.ledger()
    ledger.setServerTime(realAfterLock + 60)
    XCTAssertEqual(backIn(ledger, .wii), 24 * 3600 - 60)
  }
}
#endif
