// SPDX-License-Identifier: GPL-2.0-or-later
//
// gc-emu: GameCube and Wii: the loading card from the moment the play screen opens until the game draws its
// first frame.

#if os(iOS)
import SwiftUI
import UIKit

struct DolphinLoadingOverlay: View {
  let game: TVGameItem
  let isWii: Bool
  @State private var started = false
  @State private var openedAt = Date()
  @State private var sawZero = false
  @State private var sawRunning = false
  @State private var failed = false
  @State private var slow = false

  /// The picture's shape once the game reports it; until then the play screen uses the screen's own shape.
  var aspect: CGFloat? = nil

  var body: some View {
    GeometryReader { proxy in
      if failed {
        GameStartFailedCard(title: Self.title(game),
                            message: L("This game couldn't be started. The file may be missing, damaged or not fully copied. Copy it again from your own dump."),
                            onClose: close)
        .position(x: proxy.size.width / 2, y: proxy.size.height * 0.4)
      } else if !started {
        let size = proxy.size
        let portrait = size.height > size.width
        // Portrait: the picture fills the width at the top (at most two thirds of the height), like the play screen.
        let top = proxy.safeAreaInsets.top
        let pictureHeight = portrait ? min((size.height - top) * 0.66, size.width / max(aspect ?? size.width / max(size.height, 1), 0.01)) : size.height
        let centerY = portrait ? top + pictureHeight / 2 : size.height / 2
        GameLoadingCard(title: Self.title(game), artwork: game.hasCoverArt ? game.coverImage : game.bannerImage,
                        symbol: isWii ? "av.remote" : "cube", status: L("Loading"),
                        note: slow ? L("This is taking longer than usual. If nothing appears, the file may be damaged or not fully copied.") : nil,
                        onClose: slow ? close : nil)
          .scaleEffect(min(1, max(0.72, pictureHeight / 270)))
          .position(x: size.width / 2, y: centerY)
          .transition(.opacity)
      }
    }
    .allowsHitTesting(failed || slow)
    .onReceive(Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()) { _ in check() }
  }

  /// Done once the core counts frames. The count from the last game can linger for a moment before the new one
  /// resets it, so a frame only counts after a zero was seen or after three seconds.
  private func check() {
    guard !started, !failed else { return }
    let elapsed = Date().timeIntervalSince(openedAt)
    let running = TVEmulationBridge.isRunning()
    if running { sawRunning = true }
    // The core starts within a second or two, long before the first frame; if it never does, the file couldn't be booted.
    if (elapsed > 1.5 && !FileManager.default.fileExists(atPath: game.filePath)) || (elapsed > 8 && !sawRunning) {
      withAnimation(.easeOut(duration: 0.2)) { failed = true }
      return
    }
    let fps = running ? (DOLPerfBridge.snapshot()["fps"]?.doubleValue ?? 0) : 0
    if fps <= 0 { sawZero = true }
    if fps > 0 && (sawZero || elapsed > 3) {
      withAnimation(.easeOut(duration: 0.3)) { started = true }
    } else if elapsed > 30, !slow {
      withAnimation { slow = true }
    }
  }

  private func close() {
    TVEmulationBridge.stop()
    NotificationCenter.default.post(name: Notification.Name("DOLEmulationRequestExitToLibrary"), object: nil)
  }

  static func title(_ game: TVGameItem) -> String {
    game.title.isEmpty ? URL(fileURLWithPath: game.filePath).deletingPathExtension().lastPathComponent : game.title
  }
}
#endif
