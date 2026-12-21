// SPDX-License-Identifier: GPL-2.0-or-later
//
// Daily free play: each console gets 15 minutes of play per device, shared by all its games. When they run
// out, free play on that console is locked for 24 hours, then comes back with 15 fresh minutes.
//
// Lock time is measured with the monotonic clock (keeps counting in sleep, can't be set by the user), so
// changing the date, time zone or daylight saving does nothing. After a restart the monotonic clock starts
// again: only the time since the restart counts, unless a time server says how long the device was off.

import Foundation

public enum FreePlayConsole: String, CaseIterable, Codable, Sendable {
  case gameCube = "gamecube"
  case wii
  case wiiU = "wiiu"
  case threeDS = "3ds"

  public var name: String {
    switch self {
    case .gameCube: "GameCube"
    case .wii: "Wii"
    case .wiiU: "Wii U"
    case .threeDS: "3DS"
    }
  }
}

public struct FreePlayClockReading: Equatable, Sendable {
  public var wall: Date
  /// Seconds since this boot, including sleep.
  public var monotonic: TimeInterval
  /// Changes on every restart.
  public var boot: String

  public init(wall: Date, monotonic: TimeInterval, boot: String) {
    self.wall = wall
    self.monotonic = monotonic
    self.boot = boot
  }

  public static func now() -> FreePlayClockReading {
    FreePlayClockReading(wall: Date(), monotonic: Double(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1e9, boot: bootID)
  }

  private static let bootID: String = {
    var size = 0
    guard sysctlbyname("kern.bootsessionuuid", nil, &size, nil, 0) == 0, size > 0 else { return "" }
    var buffer = [CChar](repeating: 0, count: size)
    guard sysctlbyname("kern.bootsessionuuid", &buffer, &size, nil, 0) == 0 else { return "" }
    return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
  }()
}

/// One console's allowance, as stored in the Keychain.
public struct FreePlayRecord: Codable, Equatable, Sendable {
  /// Play counted against the current 15 minutes.
  public var used: TimeInterval = 0
  /// Set while locked: how much of the 24 hours has passed.
  public var lockPassed: TimeInterval?
  /// When the record was last brought up to date.
  public var wall: Date = .distantPast
  public var monotonic: TimeInterval = 0
  public var boot: String = ""
  /// The last moment a time server's time was known, and how much of the lock had passed then.
  public var realTime: Date?
  public var lockPassedAtRealTime: TimeInterval?

  public init() {}
}

public enum FreePlayState: Equatable, Sendable {
  case available(left: TimeInterval)
  case locked(backIn: TimeInterval)
}

public struct FreePlayRules: Equatable, Sendable {
  public var allowance: TimeInterval
  public var lock: TimeInterval
  public var warning: TimeInterval

  public init(allowance: TimeInterval = 15 * 60, lock: TimeInterval = 24 * 3600, warning: TimeInterval = 60) {
    self.allowance = allowance
    self.lock = lock
    self.warning = warning
  }

  public static let standard = FreePlayRules()
}

public extension FreePlayRecord {
  /// Brings the lock up to date. `realNow` is the time server's time, if known.
  mutating func advance(to now: FreePlayClockReading, realNow: Date?, rules: FreePlayRules) {
    let passed: TimeInterval
    if boot == now.boot, !boot.isEmpty, now.monotonic >= monotonic {
      passed = now.monotonic - monotonic
    } else {
      // Restarted: only the time since the restart is known. The date can only lower it.
      passed = min(now.monotonic, max(0, now.wall.timeIntervalSince(wall)))
    }
    if var lockPassed {
      lockPassed += passed
      if let realNow, let realTime, let base = lockPassedAtRealTime {
        lockPassed = max(lockPassed, base + realNow.timeIntervalSince(realTime))
      }
      if lockPassed >= rules.lock {
        self.lockPassed = nil
        used = 0
      } else {
        self.lockPassed = lockPassed
      }
    }
    if lockPassed == nil {
      realTime = nil
      lockPassedAtRealTime = nil
    } else if let realNow {
      realTime = realNow
      lockPassedAtRealTime = lockPassed
    }
    wall = now.wall
    monotonic = now.monotonic
    boot = now.boot
  }

  func state(rules: FreePlayRules) -> FreePlayState {
    if let lockPassed { return .locked(backIn: max(0, rules.lock - lockPassed)) }
    return .available(left: max(0, rules.allowance - used))
  }

  enum PlayEvent: Equatable, Sendable { case warning, ranOut }

  /// Counts `seconds` of play. Running out starts the 24-hour lock.
  mutating func play(_ seconds: TimeInterval, rules: FreePlayRules) -> PlayEvent? {
    guard lockPassed == nil, seconds > 0 else { return nil }
    let before = rules.allowance - used
    used = min(rules.allowance, used + seconds)
    let left = rules.allowance - used
    if left <= 0 {
      lockPassed = 0
      return .ranOut
    }
    if before > rules.warning, left <= rules.warning { return .warning }
    return nil
  }
}

public protocol FreePlayStorage: AnyObject {
  func load(_ console: FreePlayConsole) -> FreePlayRecord?
  func save(_ record: FreePlayRecord, for console: FreePlayConsole)
}

public final class MemoryFreePlayStorage: FreePlayStorage {
  public var records: [FreePlayConsole: FreePlayRecord] = [:]
  public init() {}
  public func load(_ console: FreePlayConsole) -> FreePlayRecord? { records[console] }
  public func save(_ record: FreePlayRecord, for console: FreePlayConsole) { records[console] = record }
}

/// Kept in the Keychain so deleting and reinstalling the app doesn't reset it. This device only, never synced.
public final class KeychainFreePlayStorage: FreePlayStorage {
  private let service: String

  public init(service: String = "app.iridia.freeplay") {
    self.service = service
  }

  private func query(_ console: FreePlayConsole) -> [String: Any] {
    [kSecClass as String: kSecClassGenericPassword,
     kSecAttrService as String: service,
     kSecAttrAccount as String: console.rawValue]
  }

  public func load(_ console: FreePlayConsole) -> FreePlayRecord? {
    var q = query(console)
    q[kSecReturnData as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var item: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
    return try? JSONDecoder().decode(FreePlayRecord.self, from: data)
  }

  public func save(_ record: FreePlayRecord, for console: FreePlayConsole) {
    guard let data = try? JSONEncoder().encode(record) else { return }
    let q = query(console)
    let update: [String: Any] = [kSecValueData as String: data]
    if SecItemUpdate(q as CFDictionary, update as CFDictionary) == errSecItemNotFound {
      var add = q
      add[kSecValueData as String] = data
      add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
      SecItemAdd(add as CFDictionary, nil)
    }
  }

  public func remove(_ console: FreePlayConsole) {
    SecItemDelete(query(console) as CFDictionary)
  }
}

/// The allowance for every console. Reads and writes through the storage, so a new instance (a relaunch or a
/// reinstall) picks up where the last one stopped.
@MainActor
public final class FreePlayLedger {
  public let storage: FreePlayStorage
  public var rules: FreePlayRules
  public var clock: () -> FreePlayClockReading
  private var records: [FreePlayConsole: FreePlayRecord] = [:]
  /// Server time and the monotonic clock when it was read, this boot only.
  private var server: (date: Date, monotonic: TimeInterval, boot: String)?

  public init(storage: FreePlayStorage, rules: FreePlayRules = .standard,
              clock: @escaping () -> FreePlayClockReading = FreePlayClockReading.now) {
    self.storage = storage
    self.rules = rules
    self.clock = clock
  }

  private func realNow(_ now: FreePlayClockReading) -> Date? {
    guard let server, server.boot == now.boot, !now.boot.isEmpty else { return nil }
    return server.date.addingTimeInterval(now.monotonic - server.monotonic)
  }

  private func current(_ console: FreePlayConsole) -> FreePlayRecord {
    var record = records[console] ?? storage.load(console) ?? FreePlayRecord()
    let now = clock()
    record.advance(to: now, realNow: realNow(now), rules: rules)
    records[console] = record
    return record
  }

  public func state(_ console: FreePlayConsole) -> FreePlayState {
    current(console).state(rules: rules)
  }

  /// Counts play time. Saves every few seconds and whenever something changes.
  public func play(_ seconds: TimeInterval, on console: FreePlayConsole) -> FreePlayRecord.PlayEvent? {
    var record = current(console)
    let event = record.play(seconds, rules: rules)
    if event == .ranOut {
      record.realTime = realNow(clock())
      record.lockPassedAtRealTime = record.realTime == nil ? nil : 0
    }
    records[console] = record
    if event != nil || Int(record.used) % 5 == 0 { storage.save(record, for: console) }
    return event
  }

  public func save(_ console: FreePlayConsole) {
    storage.save(current(console), for: console)
  }

  /// A time server's answer, for a lock that ran while the device was off.
  public func setServerTime(_ date: Date) {
    let now = clock()
    server = (date, now.monotonic, now.boot)
    for console in FreePlayConsole.allCases where (records[console] ?? storage.load(console)) != nil {
      storage.save(current(console), for: console)
    }
  }

  /// Reads the `Date` header of a small request. Never blocks; fails quietly offline.
  public func checkServerTime() async {
    var request = URLRequest(url: URL(string: "https://www.apple.com")!, timeoutInterval: 3)
    request.httpMethod = "HEAD"
    request.cachePolicy = .reloadIgnoringLocalCacheData
    let session = URLSession(configuration: .ephemeral)
    guard let (_, response) = try? await session.data(for: request),
          let header = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Date") else { return }
    let parser = DateFormatter()
    parser.locale = Locale(identifier: "en_US_POSIX")
    parser.timeZone = TimeZone(identifier: "GMT")
    parser.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
    if let date = parser.date(from: header) { setServerTime(date) }
  }
}
