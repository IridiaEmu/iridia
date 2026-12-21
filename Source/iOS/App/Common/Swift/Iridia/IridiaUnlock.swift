// SPDX-License-Identifier: GPL-2.0-or-later
//
// gc-emu: the app's single UnlockStore (IridiaStore package) and free play on the free tier: 15 minutes
// every 24 hours on each console, to see how Iridia runs. Wording rule (Guideline 3.1.1): never a "trial".

#if os(iOS)
import Foundation
import IridiaStore
import SwiftUI

@MainActor
enum IridiaUnlock {
  static let store = UnlockStore()

  /// Developer override for builds without App Store Connect (free-team installs):
  /// `-iridiaUnlocked YES` / `NO`. Never compiled into App Store builds. A build made with the
  /// IRIDIA_DEV_UNLOCKED compilation condition starts unlocked (developer builds).
  private static var devOverride: Bool? {
    #if APPSTORE
    return nil
    #else
    // Launch arguments arrive as strings ("YES"), so read them with bool(forKey:) rather than as? Bool.
    let d = UserDefaults.standard
    if d.object(forKey: "iridiaUnlocked") != nil { return d.bool(forKey: "iridiaUnlocked") }
    #if IRIDIA_DEV_UNLOCKED
    return true
    #else
    return nil
    #endif
    #endif
  }

  static var isUnlocked: Bool { devOverride ?? store.isUnlocked }

  /// Asks StoreKit (offline too, from its own cache) before a free play session starts, so a player who
  /// bought on another device or reinstalled never sees a session.
  static func confirmedUnlocked() async -> Bool {
    if isUnlocked { return true }
    await store.refreshEntitlement()
    return isUnlocked
  }

  static func start() {
    store.start()
    ReviewPrompt.observe()
  }

  /// Free play time for every console, kept in the Keychain.
  static let freePlay: FreePlayLedger = {
    let storage = KeychainFreePlayStorage()
    var rules = FreePlayRules.standard
    #if !APPSTORE
    // Test hooks: -iridiaFreePlaySeconds 30 -iridiaFreePlayLockSeconds 60 -iridiaFreePlayReset YES
    let d = UserDefaults.standard
    if d.double(forKey: "iridiaFreePlaySeconds") > 0 { rules.allowance = d.double(forKey: "iridiaFreePlaySeconds") }
    if d.double(forKey: "iridiaFreePlayLockSeconds") > 0 { rules.lock = d.double(forKey: "iridiaFreePlayLockSeconds") }
    if d.bool(forKey: "iridiaFreePlayReset") { FreePlayConsole.allCases.forEach(storage.remove) }
    #endif
    return FreePlayLedger(storage: storage, rules: rules)
  }()

  /// How long until free play is back on `console`, or nil if it can be played (or the player bought it).
  static func lockedFor(_ console: FreePlayConsole, in ledger: FreePlayLedger = freePlay) -> TimeInterval? {
    guard !isUnlocked, case .locked(let backIn) = ledger.state(console) else { return nil }
    return backIn
  }
}

/// Counts GameCube and Wii play on the free tier against the console's 15 minutes. Owned by EmulationScreen.
@MainActor
final class FreePlaySession: ObservableObject {
  @Published var showUnlock = false
  /// True once the time ran out; the player can still unlock from the sheet.
  @Published private(set) var ended = false
  private(set) var console: FreePlayConsole = .gameCube

  private let ledger: FreePlayLedger
  private var ticker: Timer?
  private var last = Date()
  private var pauseToken: PauseArbiter.Token?
  private var starting = false
  /// Left the game (or bought) before the purchase check finished: don't start.
  private var stopped = false

  init(ledger: FreePlayLedger = IridiaUnlock.freePlay) {
    self.ledger = ledger
  }

  /// Benchmarks and unlocked players never count.
  var isActive: Bool { ticker != nil }

  var left: TimeInterval? {
    guard isActive, case .available(let left) = ledger.state(console) else { return nil }
    return left
  }

  var backIn: TimeInterval {
    if case .locked(let backIn) = ledger.state(console) { return backIn }
    return ledger.rules.lock
  }

  func begin(console: FreePlayConsole) {
    self.console = console
    let benchmarking = GCEmuBenchmark.isRunning
    GCEmuStatsOverlay.forced = !IridiaUnlock.isUnlocked   // free play always shows FPS · speed
    guard !IridiaUnlock.isUnlocked, !benchmarking, ticker == nil, !starting else { return }
    starting = true
    stopped = false
    Task { @MainActor in
      let paid = await IridiaUnlock.confirmedUnlocked()
      starting = false
      if paid { GCEmuStatsOverlay.forced = false; return }
      guard ticker == nil, !stopped else { return }
      startTicking()
      await ledger.checkServerTime()
    }
  }

  private func startTicking() {
    last = Date()
    GCEmuStatsOverlay.freePlayLeft = { [weak self] in self?.left }
    switch ledger.state(console) {
    case .available(let left):
      EmulationToast.post(UnlockText.started(left: left, on: console))
      ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated { self?.tick() }
      }
    case .locked:
      // Normally stopped before the game opens; if not, hold the game without touching its saves.
      ended = true
      pauseToken = PauseArbiter.shared.claim("free-play-session")
      showUnlock = true
    }
  }

  func end() {
    stopped = true
    if ticker != nil { ledger.save(console) }
    ticker?.invalidate()
    ticker = nil
    GCEmuStatsOverlay.freePlayLeft = nil
    releasePause()
  }

  /// Bought from the sheet: stop counting and let the game continue.
  func unlocked() {
    GCEmuStatsOverlay.forced = false
    showUnlock = false
    ended = false
    end()
    PauseArbiter.shared.userResume()
  }

  private func tick() {
    let now = Date()
    let elapsed = now.timeIntervalSince(last)
    last = now
    if IridiaUnlock.isUnlocked { unlocked(); return }   // bought elsewhere (e.g. Settings)
    guard TVEmulationBridge.isRunning(), !TVEmulationBridge.isPaused(), elapsed > 0 else { return }
    // A long gap (app suspended, debugger) counts as at most a few seconds of play.
    switch ledger.play(min(elapsed, 5), on: console) {
    case .warning: EmulationToast.post(UnlockText.oneMinuteLeft(on: console))
    case .ranOut: expire()
    case nil: break
    }
  }

  private func expire() {
    ticker?.invalidate()
    ticker = nil
    GCEmuStatsOverlay.freePlayLeft = nil
    ended = true
    // Keep the player's progress: resume point now; the memory card is written when the game stops.
    // Grab the Continue picture while the game is still drawing, then save and pause a moment later.
    SaveStateService.captureAutoThumbnail(live: true)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [self] in
      // Left the game or bought it in the meantime: the stop path saves, nothing to show.
      guard ended, TVEmulationBridge.isRunning() else { return }
      SaveStateService.saveAutoStateNow()
      pauseToken = PauseArbiter.shared.claim("free-play-session")
      showUnlock = true
    }
  }

  private func releasePause() {
    if let token = pauseToken {
      PauseArbiter.shared.release(token)
      pauseToken = nil
    }
  }
}
#endif
