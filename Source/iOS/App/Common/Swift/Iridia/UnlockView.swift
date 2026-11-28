// SPDX-License-Identifier: GPL-2.0-or-later
//
// gc-emu: "Unlock Full Version" screen. Shown when the free minutes run out or are used up, and from the
// shelf / Settings. States exactly what the purchase gives and that it's one-time (Guideline 3.1.1/3.1.2(c)
// style disclosure), has Restore Purchases, and always offers "Not now".

#if os(iOS)
import IridiaStore
import SwiftUI

struct UnlockView: View {
  enum Context: Equatable {
    /// The free minutes ran out during a game.
    case timeUp(FreePlayConsole, backIn: TimeInterval)
    /// Opening a game on a console whose free minutes are used up.
    case locked(FreePlayConsole, backIn: TimeInterval)
    case browsing
  }

  let context: Context
  /// Called after a successful purchase or restore.
  let onUnlocked: () -> Void
  /// "Not now" / close.
  let onDismiss: () -> Void

  @ObservedObject private var store = IridiaUnlock.store
  @State private var message: String?

  private var buyText: String {
    guard let price = store.product?.displayPrice else { return L("Unlock Full Version") }
    return String(format: L("Unlock for %@"), price)
  }

  private var title: String {
    switch context {
    case .timeUp: UnlockText.timeUpTitle
    case .locked(_, let backIn): UnlockText.lockedTitle(backIn)
    case .browsing: L("Unlock Full Version")
    }
  }

  private var bodyText: String {
    switch context {
    case .timeUp(let console, let backIn): UnlockText.timeUpBody(backIn: backIn, on: console)
    case .locked(let console, _): UnlockText.lockedBody(on: console)
    case .browsing: UnlockText.summary + "\n\n" + UnlockText.freePlay
    }
  }

  var body: some View {
    ZStack {
      IridiaGlass.stage
      ScrollView {
        VStack(spacing: 18) {
          IridiaCubeView()
            .frame(width: 130, height: 130)
            .padding(.top, 30)
            .accessibilityHidden(true)

          VStack(spacing: 8) {
            Text(title)
              .font(.system(size: 28, weight: .bold))
              .foregroundStyle(.white)
              .multilineTextAlignment(.center)
            Text(bodyText)
              .font(.system(size: 15))
              .foregroundStyle(IridiaGlass.soft)
              .multilineTextAlignment(.center)
          }
          .padding(.horizontal, 24)

          VStack(alignment: .leading, spacing: 12) {
            ForEach(UnlockText.benefits, id: \.1) { benefit($0.0, $0.1) }
          }
          .padding(18)
          .frame(maxWidth: .infinity, alignment: .leading)
          .glassSurface(radius: 24)
          .padding(.horizontal, 20)

          VStack(spacing: 12) {
            Button {
              Task {
                message = nil
                switch await store.purchase() {
                case .unlocked: onUnlocked()
                case .cancelled: break
                case .pending: message = L("Waiting for approval. The full version unlocks as soon as it's approved.")
                case .failed(let why): message = why
                }
              }
            } label: {
              HStack(spacing: 8) {
                if store.isBusy { ProgressView().tint(Color(red: 0.07, green: 0.04, blue: 0.20)) }
                Text(buyText)
              }
              .font(.system(size: 18, weight: .bold))
              .foregroundStyle(Color(red: 0.07, green: 0.04, blue: 0.20))
              .frame(maxWidth: .infinity, minHeight: 58)
              .glassSurface(radius: 29, prominent: true)
            }
            .buttonStyle(SpringPressStyle())
            .disabled(store.isBusy)

            HStack(spacing: 12) {
              Button {
                Task {
                  message = nil
                  if await store.restore() { onUnlocked() } else { message = L("No earlier purchase found for this Apple Account.") }
                }
              } label: {
                Text(L("Restore Purchases")).frame(maxWidth: .infinity, minHeight: 50).glassSurface(radius: 25)
              }
              Button(action: onDismiss) {
                Text(isTimeUp ? L("Quit Game") : L("Not now")).frame(maxWidth: .infinity, minHeight: 50).glassSurface(radius: 25)
              }
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .buttonStyle(SpringPressStyle())
            .disabled(store.isBusy)

            if let message {
              Text(message)
                .font(.system(size: 14))
                .foregroundStyle(Color(red: 1.0, green: 0.8, blue: 0.85))
                .multilineTextAlignment(.center)
            }
          }
          .padding(.horizontal, 20)

          Text(L("Payment is charged to your Apple Account. The purchase is linked to your Apple Account and can be restored on your other devices."))
            .font(.system(size: 12))
            .foregroundStyle(IridiaGlass.dim)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 28)
            .padding(.bottom, 30)
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
      }
    }
    .environment(\.colorScheme, .dark)
    .task { if store.product == nil { await store.loadProduct() } }
  }

  private var isTimeUp: Bool {
    if case .timeUp = context { return true }
    return false
  }

  private func benefit(_ symbol: String, _ text: String) -> some View {
    HStack(spacing: 12) {
      Image(systemName: symbol)
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(Color(red: 0.79, green: 0.75, blue: 1.0))
        .frame(width: 26)
      Text(text).font(.system(size: 15, weight: .medium)).foregroundStyle(.white)
    }
  }
}
#endif
