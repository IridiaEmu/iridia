// Copyright 2026 DolphiniOS Project
// SPDX-License-Identifier: GPL-2.0-or-later

#if os(iOS) && DEBUG
import SwiftUI
import UIKit
import XCTest

@testable import Iridia

/// PNGs of the design module's pieces in light and dark, for eyeballing. Skipped unless
/// TEST_RUNNER_IRIDIA_DESIGN_SNAPSHOT_DIR is EXPORTED (not passed in TEST_ARGS), e.g.
///   export TEST_RUNNER_IRIDIA_DESIGN_SNAPSHOT_DIR=/tmp/iridia-design
///   make test TEST_ARGS="-only-testing:IridiaTests/IridiaDesignSnapshotTests"
@MainActor
final class IridiaDesignSnapshotTests: XCTestCase {
  private static let outputDirKey = "IRIDIA_DESIGN_SNAPSHOT_DIR"

  func testRenderPieces() throws {
    guard let dir = ProcessInfo.processInfo.environment[Self.outputDirKey], !dir.isEmpty else {
      throw XCTSkip("set \(Self.outputDirKey) to render design snapshots")
    }
    let out = URL(fileURLWithPath: dir, isDirectory: true)
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let size = CGSize(width: 900, height: 1100)
    for style in [UIUserInterfaceStyle.light, .dark] {
      let name = style == .dark ? "dark" : "light"
      for focused in [false, true] {
        let image = render(Self.sheet(focused: focused), size: size, style: style, scene: scene)
        try XCTUnwrap(image.pngData()).write(to: out.appendingPathComponent("design-\(name)-\(focused ? "focused" : "rest").png"))
      }
    }
  }

  private static func sheet(focused: Bool) -> some View {
    ZStack {
      LinearGradient(colors: IridiaDesign.roomStops.map { Color(uiColor: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
      VStack(alignment: .leading, spacing: IridiaDesign.Spacing.l.rawValue) {
        Text("Settings").iridiaText(.title).foregroundStyle(IridiaDesign.titleGradient)
        Text("Graphics").iridiaText(.section).foregroundStyle(IridiaDesign.color(.textPrimary))
        VStack(spacing: IridiaDesign.Spacing.m.rawValue) {
          Button {} label: {
            VStack(alignment: .leading, spacing: IridiaDesign.Spacing.xxs.rawValue) {
              Text("Internal Resolution").iridiaText(.body).foregroundStyle(IridiaDesign.color(.textPrimary))
              Text("Higher looks sharper and costs more GPU.").iridiaText(.detail).foregroundStyle(IridiaDesign.color(.textSecondary))
            }
          }
          .buttonStyle(IridiaRowButtonStyle(isFocusedOverride: focused))
          HStack(spacing: IridiaDesign.Spacing.m.rawValue) {
            Button {} label: { Text("Resume").iridiaText(.body) }.buttonStyle(IridiaTileButtonStyle(isFocusedOverride: focused))
            Button {} label: { Text("GALE01").iridiaText(.tag) }.buttonStyle(IridiaTileButtonStyle(isFocusedOverride: false))
          }
        }
        .padding(IridiaDesign.Spacing.l.rawValue)
        .iridiaPanel()
        Color.orange
          .frame(width: LibraryLayout.cardSize.width, height: LibraryLayout.cardSize.height)
          .clipShape(RoundedRectangle(cornerRadius: IridiaDesign.Radius.large.rawValue, style: .continuous))
          .iridiaCardArtFocus(isFocused: focused)
          .iridiaCardFocus(isFocused: focused)
      }
      .padding(IridiaDesign.Spacing.xl.rawValue)
    }
  }

  private func render<V: View>(_ view: V, size: CGSize, style: UIUserInterfaceStyle, scene: UIWindowScene) -> UIImage {
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(origin: .zero, size: size)
    window.overrideUserInterfaceStyle = style
    let host = UIHostingController(rootView: view)
    host.safeAreaRegions = []
    window.rootViewController = host
    window.isHidden = false
    window.layoutIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.15))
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
