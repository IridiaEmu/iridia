// SPDX-License-Identifier: GPL-2.0-or-later
//
// gc-emu: opening a game on a console whose free minutes are used up shows the unlock screen with the time until
// free play is back, instead of starting the game.

#if os(iOS)
import IridiaStore
import SwiftUI

extension FreePlayConsole {
  static func of(_ item: TVGameItem) -> FreePlayConsole {
    switch LibraryPlatformMapper.detectedCategory(for: item) {
    case .wii, .wiiWare: .wii
    default: item.isWiiTitle ? .wii : .gameCube
    }
  }
}

struct FreePlayGate<Content: View>: View {
  let console: FreePlayConsole
  @ViewBuilder let content: () -> Content
  @State private var backIn: TimeInterval?
  @Environment(\.dismiss) private var dismiss

  init(console: FreePlayConsole, @ViewBuilder content: @escaping () -> Content) {
    self.console = console
    self.content = content
    _backIn = State(initialValue: GCEmuBenchmark.isRunning ? nil : IridiaUnlock.lockedFor(console))
  }

  var body: some View {
    if let backIn {
      lockScreen(backIn)
        .task {
          // Bought on another device or reinstalled: StoreKit says so, open the game.
          if await IridiaUnlock.confirmedUnlocked() { self.backIn = nil; return }
          await IridiaUnlock.freePlay.checkServerTime()
          self.backIn = IridiaUnlock.lockedFor(console)
        }
    } else {
      content()
    }
  }

  @ViewBuilder private func lockScreen(_ backIn: TimeInterval) -> some View {
    #if canImport(IridiaCafeCore)
    if console == .wiiU {
      WiiUUnlockView(context: .locked(backIn: backIn), onUnlocked: { self.backIn = nil }, onDismiss: { dismiss() })
    } else {
      UnlockView(context: .locked(console, backIn: backIn), onUnlocked: { self.backIn = nil }, onDismiss: { dismiss() })
    }
    #else
    UnlockView(context: .locked(console, backIn: backIn), onUnlocked: { self.backIn = nil }, onDismiss: { dismiss() })
    #endif
  }
}
#endif
