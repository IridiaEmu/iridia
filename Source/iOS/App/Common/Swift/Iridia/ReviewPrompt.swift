// gc-emu: asks for an App Store rating once per version, only from players who bought the unlock, after a game
// they played for at least 10 minutes ends normally. The request comes once they are back on the shelf.

import StoreKit
import UIKit

@MainActor
enum ReviewPrompt {
  nonisolated static let minimumPlay: TimeInterval = 10 * 60
  private static let askedVersionKey = "reviewPromptAskedVersion"
  private static var startedAt: Date?
  private static var observers: [NSObjectProtocol] = []

  /// GameCube and Wii report start and end through notifications; Wii U calls gameStarted/gameEnded itself.
  static func observe() {
    guard observers.isEmpty else { return }
    let center = NotificationCenter.default
    observers.append(center.addObserver(forName: Notification.Name("DOLEmulationDidStartNotification"), object: nil,
                                        queue: .main) { _ in MainActor.assumeIsolated { gameStarted() } })
    observers.append(center.addObserver(forName: Notification.Name("DOLEmulationDidEndNotification"), object: nil,
                                        queue: .main) { _ in MainActor.assumeIsolated { gameEnded() } })
  }

  static func gameStarted(at now: Date = Date()) {
    if startedAt == nil { startedAt = now }
  }

  static func gameEnded(at now: Date = Date(), defaults: UserDefaults = .standard) {
    guard let started = startedAt else { return }
    startedAt = nil
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    guard shouldAsk(played: now.timeIntervalSince(started), unlocked: IridiaUnlock.isUnlocked,
                    benchmarking: GCEmuBenchmark.isRunning, version: version,
                    askedVersion: defaults.string(forKey: askedVersionKey)) else { return }
    defaults.set(version, forKey: askedVersionKey)
    // Give the shelf time to come back before the system sheet appears.
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
      guard let scene = UIApplication.shared.connectedScenes
        .compactMap({ $0 as? UIWindowScene })
        .first(where: { $0.activationState == .foregroundActive && $0.session.role == .windowApplication }) else { return }
      AppStore.requestReview(in: scene)
    }
  }

  nonisolated static func shouldAsk(played: TimeInterval, unlocked: Bool, benchmarking: Bool, version: String,
                                    askedVersion: String?) -> Bool {
    unlocked && !benchmarking && played >= minimumPlay && !version.isEmpty && askedVersion != version
  }
}
