// SPDX-License-Identifier: GPL-2.0-or-later
//
// Games that come on more than one disc: every disc has the same game ID and its own disc number
// in the header. The library's other discs go to the core with the boot disc, so the drive can
// change between them when the game asks, from the pause menu, or for a save state.

import Foundation

protocol DiscEntry {
  var gameID: String { get }
  var discNumber: Int { get }
  var filePath: String { get }
  var platform: Int { get }
}

extension TVGameItem: DiscEntry {}

@objc final class DiscSet: NSObject {
  static let lastDiscKey = "last_disc_v1"

  /// Every disc of `item`'s game in `library`, one per disc number, in disc order.
  static func discs<T: DiscEntry>(of item: T, in library: [T]) -> [T] {
    guard isDiscGame(item) else { return [item] }
    var byNumber: [Int: T] = [:]
    for entry in library where isDiscGame(entry) && entry.gameID == item.gameID && entry.platform == item.platform {
      if byNumber[entry.discNumber] == nil { byNumber[entry.discNumber] = entry }
    }
    byNumber[item.discNumber] = item
    return byNumber.keys.sorted().compactMap { byNumber[$0] }
  }

  /// The boot disc first, then the discs after it, wrapping around: the order the core changes in.
  static func bootOrder<T: DiscEntry>(for item: T, discs: [T]) -> [String] {
    guard let index = discs.firstIndex(where: { $0.filePath == item.filePath }), discs.count > 1 else { return [item.filePath] }
    return (discs[index...] + discs[..<index]).map(\.filePath)
  }

  /// "Disc 2" for the second disc of a game that has more than one, else nil.
  static func label<T: DiscEntry>(for item: T, in library: [T]) -> String? {
    guard isDiscGame(item), item.discNumber > 0 || discs(of: item, in: library).count > 1 else { return nil }
    return discName(item.discNumber)
  }

  static func discName(_ number: Int) -> String {
    String(format: L("Disc %d"), number + 1)
  }

  private static func isDiscGame<T: DiscEntry>(_ item: T) -> Bool {
    item.gameID.count == 6 && (item.platform == 0 || item.platform == 2)
  }

  /// The discs the running game was started with, in disc order.
  private(set) static var running: [TVGameItem] = []

  static var library: [TVGameItem] { TVLibraryBridge.currentGames() }

  @objc static func bootPaths(for path: String) -> [String] {
    let games = library
    guard let item = games.first(where: { $0.filePath == path }) else {
      running = []
      return [path]
    }
    running = discs(of: item, in: games)
    if running.count > 1 { remember(item) }
    return bootOrder(for: item, discs: running)
  }

  /// Called as the game stops, so the shelf starts the disc the player was on next time.
  @objc static func rememberRunningDisc(_ number: Int) {
    guard running.count > 1, let disc = running.first(where: { $0.discNumber == number }) else { return }
    remember(disc)
  }

  static func remember(_ item: TVGameItem, in defaults: UserDefaults = .standard) {
    var map = defaults.dictionary(forKey: lastDiscKey) as? [String: String] ?? [:]
    map[item.gameID] = StablePath.key(item.filePath)
    defaults.set(map, forKey: lastDiscKey)
  }

  /// The disc of this game the player last played, if it is still in the library.
  static func lastPlayedDisc<T: DiscEntry>(of discs: [T], in defaults: UserDefaults = .standard) -> T? {
    guard let first = discs.first,
          let key = (defaults.dictionary(forKey: lastDiscKey) as? [String: String])?[first.gameID] else { return nil }
    return discs.first { StablePath.key($0.filePath) == key }
  }

  static func change(to item: TVGameItem) {
    TVEmulationBridge.changeDisc(toPath: item.filePath)
    if running.count > 1 { remember(item) }
  }
}

#if os(iOS)
/// The pause menu's Change Disc choices.
enum DiscChangeMenu {
  /// The running game's discs from the library; just the game itself when it has one.
  static func discs(for game: TVGameItem) -> [TVGameItem] {
    let running = DiscSet.running.filter { $0.gameID == game.gameID }
    return running.isEmpty ? [game] : running
  }

  static func isCurrent(_ disc: TVGameItem) -> Bool {
    disc.discNumber == TVEmulationBridge.currentDiscNumber()
  }

  static func change(to disc: TVGameItem, then resume: () -> Void) {
    guard !isCurrent(disc) else { return }
    DiscSet.change(to: disc)
    EmulationToast.post(String(format: L("Changing to %@"), DiscSet.discName(disc.discNumber)))
    resume()
  }

  static func chooseFile(for game: TVGameItem, then resume: @escaping () -> Void) {
    GameFilePicker.present(allowsMultiple: false) { urls in
      guard let url = urls.first else { return }
      // The core reads the disc for the rest of the game, so access to a file from another app stays open.
      _ = url.startAccessingSecurityScopedResource()
      guard TVGameItem.systemOfFile(atPath: url.path) == (game.isWiiTitle ? 2 : 1) else {
        IridiaAlert.show(L("Can't Use This File"),
                         game.isWiiTitle ? L("Choose a Wii disc image.") : L("Choose a GameCube disc image."),
                         look: game.isWiiTitle ? .wii : .gameCube)
        return
      }
      TVEmulationBridge.changeDisc(toPath: url.path)
      EmulationToast.post(L("Changing discs"))
      resume()
    }
  }

  private static let stateDiscObserver: NSObjectProtocol = {
    NotificationCenter.default.addObserver(forName: Notification.Name("IridiaStateNeedsDisc"), object: nil, queue: .main) { note in
      guard let number = note.userInfo?["disc"] as? Int else { return }
      IridiaAlert.show(String(format: L("%@ Needed"), DiscSet.discName(number)),
                       String(format: L("This save state was made on %@. Add that disc to your shelf, start the game again, then load the state."),
                              DiscSet.discName(number)))
    }
  }()

  static func installStateDiscObserver() { _ = stateDiscObserver }

  /// For the full pause grid, which has no room for a menu: the same choices in a popup.
  static func showChooser(for game: TVGameItem, then resume: @escaping () -> Void) {
    let current = TVEmulationBridge.currentDiscNumber()
    var buttons = discs(for: game).filter { !isCurrent($0) }.map { disc in
      IridiaAlertButton(DiscSet.discName(disc.discNumber)) { change(to: disc, then: resume) }
    }
    buttons.append(IridiaAlertButton(L("Choose a File…")) { chooseFile(for: game, then: resume) })
    buttons.append(IridiaAlertButton(L("Cancel"), .cancel))
    let message = current >= 0 ? String(format: L("%@ is in the drive."), DiscSet.discName(current)) : nil
    IridiaAlert.show(title: L("Change Disc"), message: message, buttons: buttons, look: game.isWiiTitle ? .wii : .gameCube)
  }
}
#endif
