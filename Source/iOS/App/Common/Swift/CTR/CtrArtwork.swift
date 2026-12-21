// SPDX-License-Identifier: GPL-2.0-or-later
//
// gc-emu: 3DS artwork. A game shows its own icon (from its SMDH) unless the player picked a picture.

#if os(iOS) && canImport(IridiaCtrCore)
import SwiftUI
import UIKit

enum CtrArtwork {
  static let changed = Notification.Name("CtrArtworkChanged")

  /// Library/Application Support/IridiaCtr/Artwork (hidden from Files).
  static let dir: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("IridiaCtr/Artwork", isDirectory: true)

  private static let cache = NSCache<NSString, UIImage>()

  /// By program ID, so a renamed or reinstalled game keeps its picture; homebrew without one by file name.
  static func key(_ game: CtrGame) -> String {
    if game.programID != 0 { return String(format: "%016llx", game.programID) }
    let name = URL(fileURLWithPath: game.id).lastPathComponent
    return "file-" + name.map { $0.isLetter || $0.isNumber || $0 == "." ? String($0) : "_" }.joined()
  }

  static func customURL(_ game: CtrGame) -> URL { dir.appendingPathComponent("custom-\(key(game)).png") }

  static func hasCustom(_ game: CtrGame) -> Bool { FileManager.default.fileExists(atPath: customURL(game).path) }

  static func custom(_ game: CtrGame) -> UIImage? {
    let path = customURL(game).path
    if let hit = cache.object(forKey: path as NSString) { return hit }
    guard let image = UIImage(contentsOfFile: path) else { return nil }
    cache.setObject(image, forKey: path as NSString)
    return image
  }

  /// The player's picture, else the game's icon.
  static func image(_ game: CtrGame) -> UIImage? { custom(game) ?? game.icon }

  @discardableResult
  static func setCustom(_ data: Data, for game: CtrGame) -> Bool {
    guard GameArtwork.savePNG(data, to: customURL(game)) else { return false }
    cache.removeAllObjects()
    NotificationCenter.default.post(name: changed, object: nil)
    return true
  }

  static func removeCustom(for game: CtrGame) {
    try? FileManager.default.removeItem(at: customURL(game))
    cache.removeAllObjects()
    NotificationCenter.default.post(name: changed, object: nil)
  }
}
#endif
