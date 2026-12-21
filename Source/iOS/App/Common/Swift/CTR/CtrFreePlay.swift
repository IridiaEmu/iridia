// SPDX-License-Identifier: GPL-2.0-or-later
//
// gc-emu: free play on 3DS, the same rules as the other consoles: paid players play without a timer; everyone
// else gets 15 minutes every 24 hours on 3DS, counted apart from GameCube, Wii and Wii U. When the minutes run
// out the game is saved to the automatic save state and paused, and the purchase screen opens.

#if os(iOS) && canImport(IridiaCtrCore)
import IridiaCtrCore
import IridiaStore
import SwiftUI

/// The save state slot kept for "time ran out" (the quick menu's slots are 1 to 3).
let ctrAutoStateSlot: Int32 = 0

@MainActor
final class CtrFreePlaySession: ObservableObject {
  @Published var showUnlock = false
  @Published private(set) var toast: String?
  @Published private(set) var left: TimeInterval?

  private let ledger: FreePlayLedger
  private var ticker: Timer?
  private var last = Date()
  private var toastHide: DispatchWorkItem?
  private var starting = false
  private var stopped = false
  /// Set by the play screen: the game is running and on screen (not paused, not in a menu).
  var playing = false {
    didSet { if playing != oldValue { NSLog("[3DS] free play: %@", playing ? "counting" : "not counting") } }
  }

  init(ledger: FreePlayLedger = IridiaUnlock.freePlay) {
    self.ledger = ledger
  }

  var isActive: Bool { ticker != nil || showUnlock }

  var backIn: TimeInterval {
    if case .locked(let backIn) = ledger.state(.threeDS) { return backIn }
    return ledger.rules.lock
  }

  func begin() {
    guard !IridiaUnlock.isUnlocked, ticker == nil, !starting else { return }
    starting = true
    stopped = false
    Task { @MainActor in
      let paid = await IridiaUnlock.confirmedUnlocked()
      starting = false
      guard !paid, ticker == nil, !stopped else { return }
      startTicking()
      await ledger.checkServerTime()
    }
  }

  private func startTicking() {
    last = Date()
    switch ledger.state(.threeDS) {
    case .available(let left):
      NSLog("[3DS] free play: %.0f s left", left)
      self.left = left
      post(UnlockText.started(left: left, on: .threeDS))
      ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated { self?.tick() }
      }
    case .locked:
      CtrBridge.setPaused(true)
      showUnlock = true
    }
  }

  func end() {
    stopped = true
    if ticker != nil { ledger.save(.threeDS) }
    ticker?.invalidate()
    ticker = nil
    left = nil
  }

  func unlocked() {
    end()
    showUnlock = false
  }

  private func tick() {
    let now = Date()
    let elapsed = now.timeIntervalSince(last)
    last = now
    if IridiaUnlock.isUnlocked { unlocked(); return }
    guard playing, UIApplication.shared.applicationState == .active, elapsed > 0 else { return }
    let event = ledger.play(min(elapsed, 5), on: .threeDS)
    if case .available(let left) = ledger.state(.threeDS) { self.left = left }
    switch event {
    case .warning:
      post(UnlockText.oneMinuteLeft(on: .threeDS))
    case .ranOut:
      NSLog("[3DS] free play: time is up; saved to the automatic state and paused")
      end()
      CtrBridge.saveStateSlot(ctrAutoStateSlot)
      CtrBridge.setPaused(true)
      showUnlock = true
    case nil:
      break
    }
  }

  private func post(_ text: String) {
    withAnimation { toast = text }
    toastHide?.cancel()
    let hide = DispatchWorkItem { [weak self] in withAnimation { self?.toast = nil } }
    toastHide = hide
    DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: hide)
  }
}
#endif
