// SPDX-License-Identifier: GPL-2.0-or-later

#if os(iOS) && DEBUG
import UIKit
import XCTest

@testable import Iridia
#if canImport(IridiaCafeCore)
import IridiaCafeCore
#endif

final class GameArtworkTests: XCTestCase {
  private static func picture(_ color: UIColor) -> Data {
    let format = UIGraphicsImageRendererFormat.default()
    format.scale = 1
    return UIGraphicsImageRenderer(size: CGSize(width: 40, height: 56), format: format).pngData { ctx in
      color.setFill()
      ctx.fill(CGRect(x: 0, y: 0, width: 40, height: 56))
    }
  }

  /// The 1.2.6 shelf lost the picture: the picker cleared its request when it closed, before Photos handed the
  /// picture over, and the shelf read the game from the cleared request.
  func testPictureArrivingAfterThePickerClosesStillFindsTheGame() {
    var pending = ArtworkPending<String>()
    pending.begin(ArtworkRequest(target: "GTST01", source: .photos))
    pending.begin(nil)
    XCTAssertEqual(pending.take(), "GTST01")
    XCTAssertNil(pending.take(), "a picture is used once")
  }

  func testANewRequestReplacesACancelledOne() {
    var pending = ArtworkPending<String>()
    pending.begin(ArtworkRequest(target: "first", source: .photos))
    pending.begin(nil)
    pending.begin(ArtworkRequest(target: "second", source: .file))
    XCTAssertEqual(pending.take(), "second")
  }

  func testNoPickerNoGame() {
    var pending = ArtworkPending<Int>()
    XCTAssertNil(pending.take())
  }

  private func demoGame(_ id: String) -> TVGameItem {
    TVGameItem(demoTitle: "Artwork Test", gameID: id, platform: 0, maker: "", countryName: "", fileSize: 1, accentHue: 0.5)
  }

  /// A cover shows at once, is still there for the item a later launch makes, and Reset Artwork removes it.
  func testCoverShowsAtOnceSurvivesRelaunchAndResets() {
    let id = "ZART01"
    let item = demoGame(id)
    defer { IridiaCovers.remove(for: item) }
    var changed = 0
    let token = NotificationCenter.default.addObserver(forName: IridiaCovers.changed, object: nil, queue: nil) { _ in changed += 1 }
    defer { NotificationCenter.default.removeObserver(token) }

    XCTAssertTrue(IridiaCovers.set(Self.picture(.orange), for: item))
    XCTAssertTrue(item.hasCoverArt)
    XCTAssertEqual(changed, 1, "the shelf redraws right away")
    // Kept by game ID inside the app's own folder, so a moved file, a relaunch or an update keeps it.
    XCTAssertTrue(item.customCoverPath.hasSuffix("/Covers/\(id).png"), item.customCoverPath)
    XCTAssertTrue(item.customCoverPath.hasPrefix(UserFolderUtil.getUserFolder()))

    let relaunched = demoGame(id)
    relaunched.reloadCover()
    XCTAssertTrue(relaunched.hasCoverArt)
    XCTAssertEqual(relaunched.coverImage.size, CGSize(width: 40, height: 56))

    IridiaCovers.remove(for: item)
    XCTAssertFalse(item.hasCoverArt)
    XCTAssertEqual(changed, 2)
    XCTAssertFalse(FileManager.default.fileExists(atPath: item.customCoverPath))
  }

  func testUnreadablePictureIsRefused() {
    let item = demoGame("ZART02")
    XCTAssertFalse(IridiaCovers.set(Data("not a picture".utf8), for: item))
    XCTAssertFalse(FileManager.default.fileExists(atPath: item.customCoverPath))
  }

  #if canImport(IridiaCafeCore)
  func testWiiUPictureIsKeptByTitleIDAndResets() {
    let title = CemuTitle()
    title.name = "Artwork Test"
    title.path = "/somewhere/Artwork Test.wua"
    title.titleId = 0x0005_0000_1F00_0A7E
    title.format = "wua"
    defer { WiiUArtwork.removeCustom(for: title) }

    XCTAssertTrue(WiiUArtwork.setCustom(Self.picture(.systemTeal), for: title))
    XCTAssertTrue(WiiUArtwork.hasCustom(title))
    XCTAssertNotNil(WiiUArtwork.image(title))

    // Same game from another file (moved, or copied again): same picture.
    let moved = CemuTitle()
    moved.path = "/elsewhere/renamed.wua"
    moved.titleId = title.titleId
    XCTAssertTrue(WiiUArtwork.hasCustom(moved))

    WiiUArtwork.removeCustom(for: title)
    XCTAssertFalse(WiiUArtwork.hasCustom(title))
  }
  #endif
}
#endif
