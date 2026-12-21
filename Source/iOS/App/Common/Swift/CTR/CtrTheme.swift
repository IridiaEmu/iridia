// SPDX-License-Identifier: GPL-2.0-or-later
//
// The 3DS tab's look: warm graphite with a coral accent in dark mode, a pale stone stage in light mode. Our own
// design (system font, SF Symbols, rounded cards).

#if os(iOS) && canImport(IridiaCtrCore)
import SwiftUI
import UIKit

enum CtrTheme {
  private static func dynamic(_ light: UIColor, _ dark: UIColor) -> Color {
    Color(UIColor { $0.userInterfaceStyle == .dark ? dark : light })
  }
  private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> UIColor {
    UIColor(red: r, green: g, blue: b, alpha: a)
  }

  static let ink = dynamic(rgb(0.13, 0.12, 0.14), rgb(0.96, 0.94, 0.93))
  static let soft = dynamic(rgb(0.36, 0.34, 0.37), rgb(0.74, 0.71, 0.70))
  static let dim = dynamic(rgb(0.50, 0.47, 0.50), rgb(0.56, 0.53, 0.53))
  static let accent = dynamic(rgb(0.86, 0.27, 0.24), rgb(1.0, 0.45, 0.40))
  static let accentTop = dynamic(rgb(0.97, 0.42, 0.36), rgb(1.0, 0.56, 0.50))
  static let deep = dynamic(rgb(0.66, 0.16, 0.15), rgb(0.80, 0.27, 0.24))
  static let onAccent = Color.white
  static let warning = dynamic(rgb(0.78, 0.20, 0.10), rgb(1.0, 0.62, 0.45))
  static let stageTop = dynamic(rgb(0.97, 0.96, 0.95), rgb(0.12, 0.11, 0.12))
  static let stageBottom = dynamic(rgb(0.90, 0.88, 0.87), rgb(0.05, 0.05, 0.06))
  static let glow = dynamic(rgb(1.0, 0.55, 0.45, 0.20), rgb(1.0, 0.40, 0.33, 0.16))
  static let surfaceTop = dynamic(rgb(1, 1, 1, 0.95), rgb(1, 1, 1, 0.11))
  static let surfaceBottom = dynamic(rgb(1, 1, 1, 0.78), rgb(1, 1, 1, 0.04))
  static let rimTop = dynamic(rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.30))
  static let rimBottom = dynamic(rgb(0.86, 0.27, 0.24, 0.22), rgb(1.0, 0.45, 0.40, 0.18))
  static let shadow = dynamic(rgb(0.35, 0.15, 0.12, 0.16), rgb(0, 0, 0, 0.45))
  static let glassTint = dynamic(UIColor(white: 1, alpha: 0.45), UIColor(white: 1, alpha: 0.06))
  static let solid = dynamic(rgb(0.985, 0.98, 0.975), rgb(0.13, 0.12, 0.13))

  static var stage: some View {
    ZStack {
      LinearGradient(colors: [stageTop, stageBottom], startPoint: .top, endPoint: .bottom)
      RadialGradient(colors: [glow, .clear], center: UnitPoint(x: 0.5, y: 0.40), startRadius: 0, endRadius: 340)
    }
    .ignoresSafeArea()
  }
}

struct CtrSurface: ViewModifier {
  var radius: CGFloat
  var prominent = false

  func body(content: Content) -> some View {
    content
      .background {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
          .fill(prominent
                ? AnyShapeStyle(LinearGradient(colors: [CtrTheme.accentTop, CtrTheme.accent, CtrTheme.deep],
                                               startPoint: .top, endPoint: .bottom))
                : AnyShapeStyle(LinearGradient(colors: [CtrTheme.surfaceTop, CtrTheme.surfaceBottom],
                                               startPoint: .top, endPoint: .bottom)))
          .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
              .strokeBorder(LinearGradient(colors: [CtrTheme.rimTop, prominent ? CtrTheme.deep : CtrTheme.rimBottom],
                                           startPoint: .top, endPoint: .bottom), lineWidth: 1)
          )
          .shadow(color: prominent ? CtrTheme.accent.opacity(0.40) : CtrTheme.shadow, radius: prominent ? 12 : 10, y: 6)
      }
  }
}

extension View {
  func ctrSurface(radius: CGFloat, prominent: Bool = false) -> some View {
    modifier(CtrSurface(radius: radius, prominent: prominent))
  }

  /// Lists and forms in the 3DS tab: the stage behind them, coral tint, clear navigation bar.
  func ctrScreen() -> some View {
    self
      .scrollContentBackground(.hidden)
      .background(CtrTheme.stage)
      .tint(CtrTheme.accent)
      .toolbarBackground(.hidden, for: .navigationBar)
  }
}

/// The tab's mark: a rounded tile holding the open handheld outline in coral.
struct CtrMark: View {
  var size: CGFloat = 40
  var body: some View {
    ZStack {
      RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        .fill(LinearGradient(colors: [CtrTheme.surfaceTop, CtrTheme.surfaceBottom], startPoint: .top, endPoint: .bottom))
        .overlay(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).strokeBorder(CtrTheme.rimBottom, lineWidth: 1))
        .shadow(color: CtrTheme.accent.opacity(0.25), radius: 4, y: 2)
      SystemIconShape(system: .ctr, weight: 1.9)
        .fill(LinearGradient(colors: [CtrTheme.accentTop, CtrTheme.deep], startPoint: .top, endPoint: .bottom))
        .frame(width: size * 0.62, height: size * 0.62)
    }
    .frame(width: size, height: size)
  }
}
#endif

#if os(iOS) && canImport(IridiaCtrCore)
import Foundation

/// 3DS strings live in their own table (CTR/Localization/<lang>.lproj/Ctr.strings), only in 3DS builds; anything
/// not there comes from the app's Core table.
func CL(_ key: String) -> String {
  NSLocalizedString(key, tableName: "Ctr", bundle: .main, value: L(key), comment: "")
}
#endif
