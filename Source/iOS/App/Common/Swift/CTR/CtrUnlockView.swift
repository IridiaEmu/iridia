// SPDX-License-Identifier: GPL-2.0-or-later

#if os(iOS) && canImport(IridiaCtrCore)
import IridiaStore
import SwiftUI

/// The unlock screen in the 3DS tab's colours: when the free minutes run out during a game, and from the 3DS
/// header or settings.
struct CtrUnlockView: View {
  enum Context: Equatable {
    case timeUp(backIn: TimeInterval)
    case locked(backIn: TimeInterval)
    case browsing
  }

  let context: Context
  let onUnlocked: () -> Void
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
    case .locked(let backIn): UnlockText.lockedTitle(backIn)
    case .browsing: L("Unlock Full Version")
    }
  }

  private var bodyText: String {
    switch context {
    case .timeUp(let backIn): UnlockText.timeUpBody(backIn: backIn, on: .threeDS)
    case .locked: UnlockText.lockedBody(on: .threeDS)
    case .browsing: UnlockText.summary + "\n\n" + UnlockText.freePlay
    }
  }

  private var isTimeUp: Bool {
    if case .timeUp = context { return true }
    return false
  }

  var body: some View {
    ZStack {
      CtrTheme.stage
      ScrollView {
        VStack(spacing: 18) {
          CtrMark(size: 96)
            .padding(.top, 36)
            .accessibilityHidden(true)

          VStack(spacing: 8) {
            Text(title)
              .font(.system(size: 28, weight: .bold))
              .foregroundStyle(CtrTheme.ink)
              .multilineTextAlignment(.center)
            Text(bodyText)
              .font(.system(size: 15))
              .foregroundStyle(CtrTheme.soft)
              .multilineTextAlignment(.center)
          }
          .padding(.horizontal, 24)

          VStack(alignment: .leading, spacing: 12) {
            ForEach(UnlockText.benefits, id: \.1) { benefit($0.0, $0.1) }
          }
          .padding(18)
          .frame(maxWidth: .infinity, alignment: .leading)
          .ctrSurface(radius: 24)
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
                if store.isBusy { ProgressView().tint(CtrTheme.onAccent) }
                Text(buyText)
              }
              .font(.system(size: 18, weight: .bold))
              .foregroundStyle(CtrTheme.onAccent)
              .frame(maxWidth: .infinity, minHeight: 58)
              .ctrSurface(radius: 29, prominent: true)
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
                Text(L("Restore Purchases")).frame(maxWidth: .infinity, minHeight: 50).ctrSurface(radius: 25)
              }
              Button(action: onDismiss) {
                Text(isTimeUp ? L("Quit Game") : L("Not now"))
                  .frame(maxWidth: .infinity, minHeight: 50).ctrSurface(radius: 25)
              }
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(CtrTheme.accent)
            .buttonStyle(SpringPressStyle())
            .disabled(store.isBusy)

            if let message {
              Text(message)
                .font(.system(size: 14))
                .foregroundStyle(CtrTheme.warning)
                .multilineTextAlignment(.center)
            }
          }
          .padding(.horizontal, 20)

          Text(L("Payment is charged to your Apple Account. The purchase is linked to your Apple Account and can be restored on your other devices."))
            .font(.system(size: 12))
            .foregroundStyle(CtrTheme.dim)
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

  private func benefit(_ symbol: String, _ text: String) -> some View {
    HStack(spacing: 12) {
      Image(systemName: symbol)
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(CtrTheme.accent)
        .frame(width: 26)
      Text(text).font(.system(size: 15, weight: .medium)).foregroundStyle(CtrTheme.ink)
    }
  }
}
#endif
