// Copyright 2026 iCube Project
// SPDX-License-Identifier: GPL-2.0-or-later

import SwiftUI

/// The GameCube pad's L and R as the game reads them right now: how far each is pressed, and whether it clicks.
/// Pull a trigger to check the click threshold and dead zone below.
struct TriggerReadoutView: View {
  let port: Int

  var body: some View {
    TimelineView(.periodic(from: .now, by: 1.0 / 30)) { _ in
      let state = TVControllerMappingBridge.triggerState(forGCPort: port)
      let values = state.prefix(2).map(\.doubleValue)
      let clicks = state.dropFirst(2).map(\.boolValue)
      VStack(alignment: .leading, spacing: 8) {
        Text(L("Trigger Test")).font(.body)
        bar(title: L("L"), value: values.first ?? 0, clicks: clicks.first ?? false)
        bar(title: L("R"), value: values.last ?? 0, clicks: clicks.last ?? false)
        Text(L("Pull each trigger. A full pull should show Click."))
          .font(.footnote).foregroundStyle(.secondary)
      }
      .padding(.vertical, 4)
      .accessibilityElement(children: .combine)
    }
  }

  private func bar(title: String, value: Double, clicks: Bool) -> some View {
    HStack(spacing: 10) {
      Text(title).font(.body.monospaced()).frame(width: 18, alignment: .leading)
      ProgressView(value: min(max(value, 0), 1))
      Text(NumericSettingSteps.label((value * 100).rounded(), suffix: "%"))
        .font(.footnote.monospacedDigit()).frame(width: 44, alignment: .trailing)
      Text(L("Click"))
        .font(.footnote.weight(.semibold))
        .foregroundStyle(clicks ? Color.accentColor : Color.secondary.opacity(0.35))
        .frame(minWidth: 44, alignment: .leading)
    }
  }
}
