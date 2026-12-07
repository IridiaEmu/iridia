// SPDX-License-Identifier: GPL-2.0-or-later
//
// gc-emu: Wii U artwork. By default a game shows its own icon, read from the game's files (meta/iconTex.tga)
// once and kept as a PNG; the player can pick their own picture instead, or go back to the game's icon.

#if os(iOS) && canImport(IridiaCafeCore)
import IridiaCafeCore
import SwiftUI
import UIKit

enum WiiUArtwork {
  /// Posted after a picture is set or removed, so shelves redraw.
  static let changed = Notification.Name("WiiUArtworkChanged")

  /// Library/Application Support/IridiaCafe/Artwork (hidden from Files).
  static let dir: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("IridiaCafe/Artwork", isDirectory: true)

  private static let cache = NSCache<NSString, UIImage>()

  /// Games are named by title ID, so a moved or renamed file keeps its picture; homebrew by file name.
  static func key(_ title: CemuTitle) -> String {
    if title.titleId != 0 { return String(format: "%016llx", title.titleId) }
    let name = URL(fileURLWithPath: title.path).lastPathComponent
    return "file-" + name.map { $0.isLetter || $0.isNumber || $0 == "." ? String($0) : "_" }.joined()
  }

  static func iconURL(_ title: CemuTitle) -> URL { dir.appendingPathComponent("icon-\(key(title)).png") }
  static func customURL(_ title: CemuTitle) -> URL { dir.appendingPathComponent("custom-\(key(title)).png") }

  static func hasCustom(_ title: CemuTitle) -> Bool { FileManager.default.fileExists(atPath: customURL(title).path) }

  /// The player's picture, else the game's icon, else nil (the case shows the title only).
  static func image(_ title: CemuTitle) -> UIImage? {
    for url in [customURL(title), iconURL(title)] {
      if let hit = cache.object(forKey: url.path as NSString) { return hit }
      if let image = UIImage(contentsOfFile: url.path) {
        cache.setObject(image, forKey: url.path as NSString)
        return image
      }
    }
    return nil
  }

  /// Reads the icons of games that don't have one kept yet. Runs during a scan, never while a game is playing.
  static func cacheIcons(_ titles: [CemuTitle]) {
    for title in titles where title.titleId != 0 {
      let url = iconURL(title)
      if FileManager.default.fileExists(atPath: url.path) { continue }
      guard let tga = CemuBridge.iconForTitle(atPath: title.path), let image = TGAImage.decode(tga) else { continue }
      GameArtwork.savePNG(image, to: url, maxHeight: 256)
    }
  }

  @discardableResult
  static func setCustom(_ data: Data, for title: CemuTitle) -> Bool {
    guard GameArtwork.savePNG(data, to: customURL(title)) else { return false }
    cache.removeAllObjects()
    NotificationCenter.default.post(name: changed, object: nil)
    return true
  }

  static func removeCustom(for title: CemuTitle) {
    try? FileManager.default.removeItem(at: customURL(title))
    cache.removeAllObjects()
    NotificationCenter.default.post(name: changed, object: nil)
  }
}
#endif
