// SPDX-License-Identifier: GPL-2.0-or-later
//
// gc-emu: Wii U on an external display (AirPlay mirroring or a cable). The TV picture goes to the external
// screen through the core's second layer; the phone keeps the controls and, unless the layout is TV only, the
// other picture.

#if os(iOS)
import SwiftUI
import UIKit

@MainActor final class ExternalScreen: ObservableObject {
  static let shared = ExternalScreen()

  @Published private(set) var connected = false
  /// A Wii U game screen is open; the external screen shows its picture instead of the GameCube and Wii view.
  @Published var wiiUPlaying = false
  /// The game has drawn its first frame. Before that the TV picture can be a solid magenta (3D World at boot).
  @Published var wiiUPictureReady = false
  #if canImport(IridiaCtrCore)
  @Published var ctrPlaying = false
  #endif

  func setConnected(_ on: Bool) {
    if connected != on { connected = on }
  }
}

/// Where the Wii U pictures go while an external display is connected.
struct WiiUExternalPlan: Equatable {
  /// The layout the phone uses (one picture at most, no windows).
  var phonePrefs: WiiUScreenPrefs
  var phoneShowsPicture: Bool
  var externalShows: WiiUScreen

  init(prefs: WiiUScreenPrefs) {
    var p = prefs
    p.swap = false
    p.windowHidden = false
    p.tvWindowInGamePad = false
    if prefs.layout == .tvOnly {
      p.layout = .tvOnly
      phoneShowsPicture = false
      externalShows = .tv
    } else if prefs.swap {
      p.layout = .tvOnly
      phoneShowsPicture = true
      externalShows = .gamePad
    } else {
      p.layout = .gamePad
      phoneShowsPicture = true
      externalShows = .tv
    }
    phonePrefs = p
  }

  /// The largest rect with the Wii U's 16:9 shape, centred in `size`.
  static func fit(_ size: CGSize) -> CGRect {
    guard size.width > 0, size.height > 0 else { return .zero }
    let w = min(size.width, size.height * 16 / 9)
    let h = w * 9 / 16
    return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
  }
}

#if canImport(IridiaCafeCore)
/// The external window's Wii U content: black with the picture fitted, or nothing (the GameCube and Wii view
/// underneath shows through).
struct WiiUExternalScreenView: View {
  @ObservedObject private var screen = ExternalScreen.shared

  var body: some View {
    if screen.wiiUPlaying {
      GeometryReader { g in
        let r = WiiUExternalPlan.fit(g.size)
        ZStack(alignment: .topLeading) {
          Color.black
          SecondScreenHost()
            .overlay { if !screen.wiiUPictureReady { Color.black } }
            .frame(width: r.width, height: r.height)
            .position(x: r.midX, y: r.midY)
        }
      }
      .ignoresSafeArea()
    } else {
      Color.clear.allowsHitTesting(false)
    }
  }
}
#endif
#endif
