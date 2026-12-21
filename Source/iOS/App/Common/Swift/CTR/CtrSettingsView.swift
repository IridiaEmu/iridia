// SPDX-License-Identifier: GPL-2.0-or-later

#if os(iOS) && canImport(IridiaCtrCore)
import IridiaStore
import SwiftUI

struct CtrSettingsView: View {
  let onUnlock: () -> Void
  let onControllers: () -> Void
  let onHelp: () -> Void

  @Environment(\.dismiss) private var dismiss
  @ObservedObject private var store = IridiaUnlock.store
  @State private var restoreMessage: String?

  var body: some View {
    List {
      Section {
        if IridiaUnlock.isUnlocked {
          Label(L("Full version unlocked"), systemImage: "checkmark.seal.fill")
            .foregroundStyle(CtrTheme.ink)
        } else {
          Button(action: onUnlock) { Label(L("Unlock Full Version"), systemImage: "lock.open") }
          Button {
            Task {
              restoreMessage = nil
              restoreMessage = await store.restore() ? L("Purchase restored.") : L("No earlier purchase found for this Apple Account.")
            }
          } label: { Label(L("Restore Purchases"), systemImage: "arrow.clockwise") }
          .disabled(store.isBusy)
        }
      } header: { Text(L("Full Version")) } footer: {
        Text(restoreMessage ?? (IridiaUnlock.isUnlocked ? UnlockText.unlockedFooter : UnlockText.settingsFooter))
      }

      Section(L("Controls")) {
        Button(action: onControllers) { Label(L("Game Controllers"), systemImage: "gamecontroller") }
      }

      Section {
        LabeledContent(CL("3DS games"), value: ".3ds, .cci, .cxi, .cia")
        LabeledContent(CL("3DS homebrew"), value: ".3dsx")
        Button(action: onHelp) { Label(L("Help"), systemImage: "questionmark.circle") }
      } header: { Text(L("Game Files")) } footer: {
        Text(CL("Iridia plays decrypted games only. Decrypt your games with your own 3DS before adding them."))
      }

      Section(L("About")) {
        LabeledContent(L("CPU"), value: L("Interpreter"))
        NavigationLink {
          AcknowledgementsView().ctrScreen()
        } label: {
          Label(L("Acknowledgements"), systemImage: "heart.text.square")
        }
        Text(CL("3DS support is experimental. Games may run slowly or show glitches. Based on Azahar (GPLv3)."))
          .font(.footnote).foregroundStyle(CtrTheme.dim)
      }
    }
    .foregroundStyle(CtrTheme.ink)
    .menuClose(title: CL("3DS Settings")) { dismiss() }
    .ctrScreen()
  }
}
#endif
