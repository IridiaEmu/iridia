// SPDX-License-Identifier: GPL-2.0-or-later
//
// The panel behind the on-screen controls when the device is upright, chosen for each console.

import GCControlsCore
import GCControlsUI
import SwiftUI

enum PadBackdrop: String, CaseIterable, Identifiable {
  case white, black, purple

  enum Console: String, CaseIterable {
    case gameCube, wii, wiiU, threeDS

    var key: String {
      switch self {
      case .gameCube: return "iridia_pad_backdrop_gamecube"
      case .wii: return "iridia_pad_backdrop_wii"
      case .wiiU: return "iridia_pad_backdrop_wiiu"
      case .threeDS: return "iridia_pad_backdrop_3ds"
      }
    }

    var defaultChoice: PadBackdrop {
      switch self {
      case .gameCube: return .purple
      case .wii: return .white
      case .wiiU, .threeDS: return .black
      }
    }
  }

  var id: String { rawValue }

  var title: String {
    switch self {
    case .white: return L("White")
    case .black: return L("Black")
    case .purple: return L("Purple")
    }
  }

  var style: ShellStyle {
    switch self {
    case .white: return .white
    case .black: return .black
    case .purple: return .purple
    }
  }

  static func choice(for console: Console, defaults: UserDefaults = .standard) -> PadBackdrop {
    choice(raw: defaults.string(forKey: console.key), for: console)
  }

  /// A stored value read back; anything unknown gives the console's default.
  static func choice(raw: String?, for console: Console) -> PadBackdrop {
    raw.flatMap { PadBackdrop(rawValue: $0) } ?? console.defaultChoice
  }

  static func set(_ choice: PadBackdrop, for console: Console, defaults: UserDefaults = .standard) {
    defaults.set(choice.rawValue, forKey: console.key)
  }

  /// The GameCube pad's shell: nil keeps the skin's own purple exactly.
  static func gameCubeShellStyle(defaults: UserDefaults = .standard) -> ShellStyle? {
    let choice = choice(for: .gameCube, defaults: defaults)
    return choice == .purple ? nil : choice.style
  }
}

/// Settings row: the background for one console, with a small preview of the shell.
struct PadBackdropRow: View {
  let console: PadBackdrop.Console
  @AppStorage private var raw: String

  init(console: PadBackdrop.Console) {
    self.console = console
    _raw = AppStorage(wrappedValue: console.defaultChoice.rawValue, console.key)
  }

  private var choice: Binding<PadBackdrop> {
    Binding(get: { PadBackdrop.choice(raw: raw, for: console) }, set: { raw = $0.rawValue })
  }

  var body: some View {
    Picker(selection: choice) {
      ForEach(PadBackdrop.allCases) { Text($0.title).tag($0) }
    } label: {
      HStack(spacing: 12) {
        PadBackdropSwatch(style: choice.wrappedValue.style)
        VStack(alignment: .leading, spacing: 2) {
          Text(L("Controller background"))
          Text(L("Behind the on-screen controls when you hold the device upright."))
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
    .pickerStyle(.menu)
  }
}

/// A small piece of the shell, drawn by the same renderer as the controls' background.
struct PadBackdropSwatch: View {
  let style: ShellStyle
  @Environment(\.displayScale) private var scale

  var body: some View {
    let size = CGSize(width: 44, height: 30)
    let wells: [(SkinShape, CGRect)] = [(.circle, CGRect(x: 8, y: 9, width: 12, height: 12)), (.pill, CGRect(x: 24, y: 11, width: 13, height: 8))]
    Image(uiImage: PadShell.image(size: size, scale: scale, cornerRadius: 0, wells: wells, style: style))
      .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.primary.opacity(0.18), lineWidth: 0.5))
      .accessibilityHidden(true)
  }
}

/// The shell behind a SwiftUI pad in portrait: covers `rect` of the overlay, with wells under `controls`
/// (in overlay coordinates). The image is rendered once per size, choice and control positions.
struct PadShellBackground: View {
  let style: ShellStyle
  let rect: CGRect
  let controls: [(SkinShape, CGRect)]
  @Environment(\.displayScale) private var scale

  var body: some View {
    let wells = controls.map { ($0.0, $0.1.offsetBy(dx: -rect.minX, dy: -rect.minY)) }
    Image(uiImage: PadShell.image(size: rect.size, scale: scale, wells: wells, style: style))
      .frame(width: rect.width, height: rect.height)
      .position(x: rect.midX, y: rect.midY)
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }
}
