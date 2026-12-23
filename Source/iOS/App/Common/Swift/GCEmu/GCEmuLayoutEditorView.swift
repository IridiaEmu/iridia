// SPDX-License-Identifier: GPL-2.0-or-later

#if os(iOS)
import GCControlsCore
import GCControlsUI
import SwiftUI

/// Edit Layout for GameCube: the GameCube pad games actually draw (GCEmuTouchPadView), in edit mode, full screen
/// as in play, so a move or resize is saved where the game reads it.
struct GCEmuLayoutEditorView: View {
  let overGame: Bool
  /// The pad picker, outside a game.
  let accessory: AnyView?
  let onDone: () -> Void
  @State private var resetToken = 0
  @State private var lTap = GCTouchTriggerTap.l
  @State private var rTap = GCTouchTriggerTap.r
  @State private var showsFullR = GCTouchTriggerTap.showsFullR

  var body: some View {
    ZStack {
      Color.black.opacity(overGame ? 0.3 : 0.85)
        .ignoresSafeArea()
      GCEmuEditingPad(resetToken: resetToken)
        .ignoresSafeArea()
      toolbar
    }
    .statusBarHidden()
  }

  private var toolbar: some View {
    VStack(spacing: 10) {
      HStack(spacing: 8) {
        Button {
          resetToken += 1
        } label: {
          Label(L("Reset"), systemImage: "arrow.counterclockwise")
        }
        .buttonStyle(.bordered)
        Button(action: onDone) {
          Label(L("Done"), systemImage: "checkmark")
        }
        .buttonStyle(.borderedProminent)
      }
      .padding(10)
      .background(.ultraThinMaterial, in: Capsule())
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 8) {
          if let accessory { accessory }
          triggerTapMenu
        }
        VStack(spacing: 8) {
          if let accessory { accessory }
          triggerTapMenu
        }
      }
      .lineLimit(1)
      .padding(8)
      .background(.ultraThinMaterial, in: Capsule())
      Text(L("Drag a control to move it. Pinch to resize it."))
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: Capsule())
      Spacer()
    }
    .padding()
  }

  /// What a plain tap on L and R does; sliding down (or a firm press) always reaches the click.
  private var triggerTapMenu: some View {
    Menu {
      Picker(L("Tap on L"), selection: Binding(get: { lTap }, set: { lTap = $0; GCTouchTriggerTap.l = $0 })) {
        Text(L("Full Press")).tag(TriggerTap.full)
        Text(L("Light Press")).tag(TriggerTap.light)
      }
      Picker(L("Tap on R"), selection: Binding(get: { rTap }, set: { rTap = $0; GCTouchTriggerTap.r = $0 })) {
        Text(L("Full Press")).tag(TriggerTap.full)
        Text(L("Light Press")).tag(TriggerTap.light)
      }
      Toggle(L("Show R Full Button"), isOn: Binding(get: { showsFullR }, set: { showsFullR = $0; GCTouchTriggerTap.showsFullR = $0 }))
      Text(L("A light press clicks when you slide down or press harder."))
    } label: {
      Label(L("Triggers"), systemImage: "l.button.roundedbottom.horizontal")
        .lineLimit(1)
    }
    .buttonStyle(.bordered)
  }
}

private struct GCEmuEditingPad: UIViewRepresentable {
  let resetToken: Int

  final class Coordinator { var lastReset = 0 }

  func makeCoordinator() -> Coordinator { Coordinator() }

  func makeUIView(context: Context) -> GCEmuTouchPadView {
    let view = GCEmuTouchPadView(frame: .zero)
    view.isEditing = true
    context.coordinator.lastReset = resetToken
    return view
  }

  func updateUIView(_ view: GCEmuTouchPadView, context: Context) {
    guard context.coordinator.lastReset != resetToken else { return }
    context.coordinator.lastReset = resetToken
    view.resetLayout()
  }
}
#endif
