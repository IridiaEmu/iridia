// SPDX-License-Identifier: GPL-2.0-or-later
//
// 3DS tab state (experimental, IRIDIA_3DS builds only). Starts the 3DS core the first time the tab opens, finds
// the player's programs in Documents/3DS (homebrew .3dsx, their own .3ds/.cci/.cxi dumps; a .cia is installed into
// the emulated SD card and then listed), and hands the chosen one to the play screen. Players bring their own
// programs, decrypted; the core doesn't play encrypted games.

#if os(iOS) && canImport(IridiaCtrCore)
import Foundation
import IridiaCtrCore
import SwiftUI
import UniformTypeIdentifiers

struct CtrGame: Identifiable, Hashable {
  let id: String
  let name: String
  let programID: UInt64
  let icon: UIImage?
  let kind: Kind

  enum Kind: String { case homebrew, cartridge, installed }

  static func == (a: CtrGame, b: CtrGame) -> Bool { a.id == b.id }
  func hash(into h: inout Hasher) { h.combine(id) }
}

@MainActor
final class CtrModel: ObservableObject {
  static let shared = CtrModel()

  enum Phase: Equatable { case idle, ready }

  @Published private(set) var phase: Phase = .idle
  @Published private(set) var games: [CtrGame] = []
  @Published private(set) var scanning = false
  @Published var playing: CtrGame?
  @Published var importing = false
  @Published var notice: String?
  /// Bad files already reported (path, size and date), kept across launches so each file is reported once.
  private var reported = Set(UserDefaults.standard.stringArray(forKey: "ctrReportedFiles") ?? [])

  static let folderName = "3DS"
  /// What the core loads: game card dumps, programs, homebrew, and their compressed (z) and bundled (b) forms.
  static let programExtensions: Set<String> = ["3ds", "cci", "zcci", "bcci", "cxi", "zcxi", "bcxi", "app", "3dsx", "z3dsx",
                                               "elf", "axf"]
  static let installExtensions: Set<String> = ["cia", "zcia", "bcia"]
  /// Files other apps hand to Iridia that go to the 3DS shelf. Not .elf (GameCube and Wii use it too) or .app
  /// (taken by apps).
  static let openExtensions: Set<String> = programExtensions.union(installExtensions).subtracting(["elf", "axf", "app"])

  /// Words for a code from CtrBridge (launch or install).
  nonisolated static func describe(_ code: String) -> String {
    switch code {
    case "CTR_ENCRYPTED":
      return CL("This game is encrypted. Decrypt it with your own 3DS first, then add it again.")
    case "CTR_INVALID": return CL("This file isn't a 3DS program Iridia can open.")
    case "CTR_GBA": return CL("This is a Game Boy Advance game for the 3DS, which Iridia can't play.")
    case "CTR_SYSTEM_FILES": return CL("This game needs system files from your own 3DS.")
    case "CTR_UNREADABLE": return CL("This file couldn't be read. It may be damaged or incomplete.")
    case "CTR_INSTALL_FAILED": return CL("This file couldn't be installed.")
    default:
      let n = Int(code.split(separator: " ").last ?? "") ?? 0
      return String(format: CL("This game couldn't be started (error %d)."), n)
    }
  }
  static let keyFiles = ["aes_keys.txt", "seeddb.bin"]

  /// Documents/3DS: what players see in Files ("On My iPhone > Iridia > 3DS").
  let gamesDir: URL
  /// Library/Application Support/IridiaCtr: the emulated SD card and NAND, system data, keys, save states.
  let userDir: URL

  private init() {
    let fm = FileManager.default
    gamesDir = fm.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(Self.folderName, isDirectory: true)
    userDir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("IridiaCtr", isDirectory: true)
    for dir in [gamesDir, userDir] { try? fm.createDirectory(at: dir, withIntermediateDirectories: true) }
  }

  func start() {
    guard phase == .idle else { return }
    CtrBridge.start(withUserDir: userDir.path)
    phase = .ready
    rescan()
  }

  /// Keys the player put next to their games are copied into the core's system data folder. Their contents are
  /// never read here or logged.
  private nonisolated static func copyKeys(from dir: URL) {
    let fm = FileManager.default
    let target = URL(fileURLWithPath: CtrBridge.systemDataDir(), isDirectory: true)
    try? fm.createDirectory(at: target, withIntermediateDirectories: true)
    for name in keyFiles {
      let source = dir.appendingPathComponent(name)
      guard fm.fileExists(atPath: source.path) else { continue }
      let dest = target.appendingPathComponent(name)
      try? fm.removeItem(at: dest)
      try? fm.copyItem(at: source, to: dest)
    }
  }

  func rescan(then done: (() -> Void)? = nil) {
    guard phase == .ready, playing == nil, !scanning else { done?(); return }
    scanning = true
    let dir = gamesDir
    Task.detached(priority: .userInitiated) {
      Self.copyKeys(from: dir)
      var failures: [(key: String, text: String)] = []
      let files = Self.walk(dir)
      for cia in files where Self.installExtensions.contains(cia.pathExtension.lowercased()) {
        guard !CtrBridge.isCIAInstalled(cia.path) else { continue }
        if let code = CtrBridge.installCIA(cia.path) { failures.append((Self.reportKey(cia), "\(cia.lastPathComponent): \(Self.describe(code))")) }
      }
      var found: [CtrGame] = []
      for url in files where Self.programExtensions.contains(url.pathExtension.lowercased()) {
        if CtrFileCheck.isEncrypted(url) {
          failures.append((Self.reportKey(url), "\(url.lastPathComponent): \(Self.describe("CTR_ENCRYPTED"))"))
          continue
        }
        guard !CtrFileCheck.isCut(url), let t = CtrBridge.title(forFile: url.path) else {
          failures.append((Self.reportKey(url), "\(url.lastPathComponent): \(Self.describe("CTR_UNREADABLE"))"))
          continue
        }
        let kind: CtrGame.Kind = ["3dsx", "z3dsx", "elf", "axf"].contains(url.pathExtension.lowercased()) ? .homebrew : .cartridge
        found.append(CtrGame(id: url.path, name: t.name, programID: t.programID, icon: Self.icon(t.iconRGBA), kind: kind))
      }
      for t in CtrBridge.installedTitles() {
        found.append(CtrGame(id: t.path, name: t.name, programID: t.programID, icon: Self.icon(t.iconRGBA), kind: .installed))
      }
      #if !APPSTORE
      if let only = UserDefaults.standard.string(forKey: "ctrShowOnly") {
        found = found.filter { $0.name.localizedCaseInsensitiveContains(only) }
      }
      #endif
      let shown = found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
      let failed = failures
      await MainActor.run {
        self.games = shown
        self.scanning = false
        let fresh = failed.filter { !self.reported.contains($0.key) }
        // Only files that are still bad stay remembered, so the list doesn't grow forever.
        self.reported = Set(failed.map(\.key))
        UserDefaults.standard.set(Array(self.reported), forKey: "ctrReportedFiles")
        if !fresh.isEmpty { self.notice = fresh.map(\.text).joined(separator: "\n") }
        done?()
      }
    }
  }

  /// A copied or replaced file gets a new date, so it is reported again.
  nonisolated static func reportKey(_ url: URL) -> String {
    let a = try? FileManager.default.attributesOfItem(atPath: url.path)
    let size = (a?[.size] as? NSNumber)?.int64Value ?? -1
    let date = (a?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
    // From Documents/ on: the app's container path changes with every update.
    let path = url.path.components(separatedBy: "/Documents/").last ?? url.path
    return "\(path)|\(size)|\(Int(date))"
  }

  func play(_ game: CtrGame) {
    guard phase == .ready, playing == nil else { return }
    CtrLastPlayed.mark(game.id)
    playing = game
  }

  func quit() {
    CtrBridge.setPaused(false)
    CtrBridge.stop()
    playing = nil
  }

  /// Picks files and copies them into the 3DS folder; .cia files are installed on the next scan.
  func chooseGameFiles() {
    let types = (Self.programExtensions.union(Self.installExtensions).sorted() + ["txt", "bin"]).compactMap { UTType(filenameExtension: $0) } + [.data]
    GameFilePicker.present(types: types, directory: gamesDir) { urls in self.add(urls) }
  }

  func add(_ urls: [URL]) {
    importing = true
    let dir = gamesDir
    Task.detached(priority: .userInitiated) {
      let fm = FileManager.default
      for url in urls {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension.lowercased()
        guard Self.programExtensions.contains(ext) || Self.installExtensions.contains(ext) || Self.keyFiles.contains(url.lastPathComponent) else { continue }
        let dest = dir.appendingPathComponent(url.lastPathComponent)
        guard url.standardizedFileURL != dest.standardizedFileURL else { continue }
        try? fm.removeItem(at: dest)
        try? fm.copyItem(at: url, to: dest)
      }
      await MainActor.run {
        self.importing = false
        self.rescan()
      }
    }
  }

  /// Removes a game from the shelf. A file in the 3DS folder is deleted; an installed game loses its program
  /// (and the .cia it came from) but keeps its save data on the SD card.
  func delete(_ game: CtrGame) {
    guard playing == nil else { return }
    let fm = FileManager.default
    let folder = gamesDir.standardizedFileURL.path
    if game.kind == .installed {
      let content = URL(fileURLWithPath: game.id).deletingLastPathComponent()
      if content.lastPathComponent == "content", content.path.hasPrefix(userDir.standardizedFileURL.path + "/") {
        try? fm.removeItem(at: content)
      }
      for cia in Self.walk(gamesDir) where cia.pathExtension.lowercased() == "cia" {
        if CtrBridge.programID(ofCIA: cia.path) == game.programID { try? fm.removeItem(at: cia) }
      }
    } else if URL(fileURLWithPath: game.id).standardizedFileURL.path.hasPrefix(folder + "/") {
      try? fm.removeItem(atPath: game.id)
    }
    CtrArtwork.removeCustom(for: game)
    CtrPrefs.removeOwn(game)
    rescan()
  }

  nonisolated private static func walk(_ dir: URL) -> [URL] {
    guard let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: [.isRegularFileKey],
                                                 options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
    var out: [URL] = []
    for case let url as URL in e {
      if e.level > 3 { e.skipDescendants(); continue }
      if (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true { out.append(url) }
    }
    return out
  }

  nonisolated private static func icon(_ rgba: Data?) -> UIImage? {
    guard let rgba, rgba.count == 48 * 48 * 4, let provider = CGDataProvider(data: rgba as CFData),
          let image = CGImage(width: 48, height: 48, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 48 * 4,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                              provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    else { return nil }
    return UIImage(cgImage: image)
  }
}

enum CtrLastPlayed {
  private static let key = "ctrLastPlayed"
  static func all() -> [String: Date] {
    let stored = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:]
    return stored.reduce(into: [:]) { $0[StablePath.key($1.key)] = Date(timeIntervalSince1970: $1.value) }
  }
  static func mark(_ id: String) {
    var stored = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:]
    stored[StablePath.key(id)] = Date().timeIntervalSince1970
    UserDefaults.standard.set(stored, forKey: key)
  }
}
#endif
