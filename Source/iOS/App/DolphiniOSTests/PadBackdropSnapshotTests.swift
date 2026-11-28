// SPDX-License-Identifier: GPL-2.0-or-later

#if os(iOS) && DEBUG
import GCControlsCore
import GCControlsUI
import SwiftUI
import UIKit
import XCTest

@testable import Iridia

/// Renders the portrait pads of every console on each background, at small phone, phone and iPad sizes, and the
/// settings row in light and dark. Skipped unless TEST_RUNNER_PAD_SNAPSHOT_DIR is exported; run once per
/// `-testLanguage` for the row.
@MainActor
final class PadBackdropSnapshotTests: XCTestCase {
  private static let outputDirKey = "PAD_SNAPSHOT_DIR"
  private static let sizes: [(String, CGSize, UIEdgeInsets)] = [
    ("se1", CGSize(width: 320, height: 568), UIEdgeInsets(top: 20, left: 0, bottom: 0, right: 0)),
    ("se3", CGSize(width: 375, height: 667), UIEdgeInsets(top: 20, left: 0, bottom: 0, right: 0)),
    ("phone", CGSize(width: 393, height: 852), UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0)),
    ("pro16", CGSize(width: 402, height: 874), UIEdgeInsets(top: 62, left: 0, bottom: 34, right: 0)),
    ("max", CGSize(width: 440, height: 956), UIEdgeInsets(top: 62, left: 0, bottom: 34, right: 0)),
    ("ipad", CGSize(width: 1024, height: 1366), UIEdgeInsets(top: 24, left: 0, bottom: 20, right: 0)),
  ]

  private var outputDir: URL!
  private var scene: UIWindowScene!
  private var saved: [String: Any] = [:]

  override func setUpWithError() throws {
    guard let dir = ProcessInfo.processInfo.environment[Self.outputDirKey], !dir.isEmpty else {
      throw XCTSkip("set \(Self.outputDirKey) to render the pad backgrounds")
    }
    outputDir = URL(fileURLWithPath: dir, isDirectory: true)
    try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
    scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    for c in PadBackdrop.Console.allCases { saved[c.key] = UserDefaults.standard.object(forKey: c.key) }
  }

  override func tearDown() {
    for c in PadBackdrop.Console.allCases { UserDefaults.standard.set(saved[c.key], forKey: c.key) }
    super.tearDown()
  }

  func testRenderPads() throws {
    for choice in PadBackdrop.allCases {
      for c in PadBackdrop.Console.allCases { PadBackdrop.set(choice, for: c) }
      for (name, size, insets) in Self.sizes {
        let gc = GCEmuTouchPadView(frame: CGRect(origin: .zero, size: size))
        try write(renderUIView(gc, size: size), "gc-\(choice)-\(name)")
        for kind in [TouchOverlayPadKind.wiiRemote, .wiiRemoteSideways, .wiiClassic] {
          let wii = ZStack {
            Color(white: 0.12)
            TouchOverlayView(padKind: kind, deviceId: 0, irMode: TCWiiTouchIRMode.gyro.rawValue,
                             store: TouchOverlayLayoutStore(fileURL: nil), previewSafeArea: insets)
          }
          try write(render(wii, size: size), "wii-\(kind.rawValue)-\(choice)-\(name)")
        }
        for mode in WiiULayoutMode.allCases {
          var prefs = WiiUScreenPrefs()
          prefs.layout = mode
          let layout = WiiUScreenLayout.compute(prefs: prefs, size: size, safe: (insets.top, 0, insets.bottom, 0),
                                                isPad: name == "ipad")
          let wiiU = ZStack(alignment: .topLeading) {
            Color.black
            Rectangle().fill(Color(white: 0.25)).frame(width: layout.main.width, height: layout.main.height)
              .offset(x: layout.main.minX, y: layout.main.minY)
            if let second = layout.second {
              Rectangle().fill(Color(white: 0.35)).frame(width: second.width, height: second.height)
                .offset(x: second.minX, y: second.minY)
            }
            let shellTop = WiiUTouchControls.portraitShellTop(size: size, pictureBottom: layout.picturesBottom)
            PadShellBackground(style: choice.style,
                               rect: CGRect(x: 0, y: shellTop, width: size.width, height: size.height - shellTop),
                               controls: WiiUTouchControls.portraitWells(size: size, pictureBottom: layout.picturesBottom))
            WiiUTouchControls(input: PadInput(), portrait: true, pictureBottom: layout.picturesBottom, lightBackground: choice == .white)
              .opacity(0.55)
              .frame(width: size.width, height: size.height)
          }
          try write(render(wiiU, size: size), "wiiu-\(mode.rawValue)-\(choice)-\(name)")
        }
      }
    }
  }

  func testRenderSettingsRow() throws {
    let language = Bundle.main.preferredLocalizations.first ?? "xx"
    let list = List {
      Section(L("Controls")) {
        Button {} label: { Label(L("Game Controllers"), systemImage: "gamecontroller") }
        PadBackdropRow(console: .gameCube)
        PadBackdropRow(console: .wii)
        PadBackdropRow(console: .wiiU)
      }
    }
    for (name, size, _) in Self.sizes where name != "max" {
      for style in [UIUserInterfaceStyle.light, .dark] {
        try write(render(list, size: CGSize(width: size.width, height: 420), style: style),
                  "row-\(language)-\(name)-\(style == .dark ? "dark" : "light")")
      }
    }
  }

  private func write(_ image: UIImage, _ name: String) throws {
    try XCTUnwrap(image.pngData()).write(to: outputDir.appendingPathComponent("\(name).png"))
  }

  private func renderUIView(_ view: UIView, size: CGSize) -> UIImage {
    let vc = UIViewController()
    vc.view.backgroundColor = UIColor(white: 0.12, alpha: 1)
    view.frame = vc.view.bounds
    view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    vc.view.addSubview(view)
    return snapshot(vc, size: size, style: .dark)
  }

  private func render<V: View>(_ view: V, size: CGSize, style: UIUserInterfaceStyle = .dark) -> UIImage {
    snapshot(UIHostingController(rootView: view.ignoresSafeArea()), size: size, style: style)
  }

  private func snapshot(_ vc: UIViewController, size: CGSize, style: UIUserInterfaceStyle) -> UIImage {
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(origin: .zero, size: size)
    window.overrideUserInterfaceStyle = style
    window.rootViewController = vc
    window.isHidden = false
    window.layoutIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.4))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 2
    let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
    window.isHidden = true
    return image
  }
}
#endif
