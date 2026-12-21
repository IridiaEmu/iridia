// SPDX-License-Identifier: GPL-2.0-or-later

#if os(iOS)
import SwiftUI
import UIKit

/// Outline icons for the three systems, drawn on SF Symbols' 24-unit grid with round caps and joins so they
/// sit with the symbols beside them in the tab bar.
struct SystemIcon: View {
  /// The icon as a template image for the system tab bar, which takes only images.
  static func tabImage(_ system: HomeSystem) -> UIImage {
    let size = CGSize(width: 26, height: 26)
    let path = SystemIconShape(system: system, weight: 1.9).path(in: CGRect(origin: .zero, size: size))
    return UIGraphicsImageRenderer(size: size).image { _ in
      UIColor.black.setFill()
      UIBezierPath(cgPath: path.cgPath).fill()
    }.withRenderingMode(.alwaysTemplate)
  }

  let system: HomeSystem
  var bold = false
  var size: CGFloat = 24

  var body: some View {
    SystemIconShape(system: system, weight: bold ? 2.3 : 1.75)
      .frame(width: size, height: size)
      .animation(.snappy(duration: 0.25), value: bold)
      .accessibilityHidden(true)
  }
}

/// Filled outline of the icon, so overlapping parts can be cut away (the Wii U's second screen).
struct SystemIconShape: Shape {
  let system: HomeSystem
  /// Stroke width in grid units.
  var weight: CGFloat

  var animatableData: CGFloat {
    get { weight }
    set { weight = newValue }
  }

  func path(in rect: CGRect) -> Path {
    let unit = min(rect.width, rect.height) / 24
    let style = StrokeStyle(lineWidth: weight * unit, lineCap: .round, lineJoin: .round)
    let place = CGAffineTransform(translationX: rect.midX - 12 * unit, y: rect.midY - 12 * unit).scaledBy(x: unit, y: unit)
    let outline: Path
    switch system {
    case .gameCube: outline = Self.cube.applying(place).strokedPath(style)
    case .wii: outline = Self.console.applying(place).strokedPath(style)
    case .wiiU:
      let gap = (weight / 2 + 1.1) * unit
      let front = Self.secondScreen.applying(place)
      let frontArea = front.boundingRect.insetBy(dx: -gap, dy: -gap)
      let back = Self.tv.applying(place).strokedPath(style)
        .subtracting(Path(roundedRect: frontArea, cornerRadius: 2.6 * unit, style: .continuous))
      outline = back.union(front.strokedPath(style))
    #if canImport(IridiaCtrCore)
    case .ctr: outline = Self.clamshell.applying(place).strokedPath(style)
    #endif
    }
    return outline
  }

  #if canImport(IridiaCtrCore)
  /// An open handheld: the upper half with its wide screen, the hinge, the lower half with the smaller screen.
  private static let clamshell: Path = {
    var p = Path()
    p.addRoundedRect(in: CGRect(x: 3.6, y: 2.4, width: 16.8, height: 9.2), cornerSize: CGSize(width: 2.2, height: 2.2))
    p.addRoundedRect(in: CGRect(x: 6.6, y: 4.9, width: 10.8, height: 4.2), cornerSize: CGSize(width: 0.8, height: 0.8))
    p.addRoundedRect(in: CGRect(x: 3.6, y: 12.4, width: 16.8, height: 9.2), cornerSize: CGSize(width: 2.2, height: 2.2))
    p.addRoundedRect(in: CGRect(x: 8.2, y: 14.6, width: 7.6, height: 4.8), cornerSize: CGSize(width: 0.8, height: 0.8))
    return p
  }()
  #endif

  private static let cube: Path = {
    var p = Path()
    let top = CGPoint(x: 12, y: 2.6), upperRight = CGPoint(x: 20.2, y: 7.3), lowerRight = CGPoint(x: 20.2, y: 16.7)
    let bottom = CGPoint(x: 12, y: 21.4), lowerLeft = CGPoint(x: 3.8, y: 16.7), upperLeft = CGPoint(x: 3.8, y: 7.3)
    let centre = CGPoint(x: 12, y: 12)
    p.addLines([top, upperRight, lowerRight, bottom, lowerLeft, upperLeft])
    p.closeSubpath()
    p.move(to: upperLeft); p.addLine(to: centre); p.addLine(to: upperRight)
    p.move(to: centre); p.addLine(to: bottom)
    return p
  }()

  private static let console: Path = {
    var p = Path(roundedRect: CGRect(x: 8.4, y: 2.4, width: 7.2, height: 16.2), cornerRadius: 2.2, style: .continuous)
    p.move(to: CGPoint(x: 12, y: 5.6)); p.addLine(to: CGPoint(x: 12, y: 11.4))
    p.move(to: CGPoint(x: 6.6, y: 21.6)); p.addLine(to: CGPoint(x: 17.4, y: 21.6))
    return p
  }()

  private static let tv = Path(roundedRect: CGRect(x: 2.4, y: 3.6, width: 16.4, height: 12.2), cornerRadius: 2.4, style: .continuous)
  private static let secondScreen = Path(roundedRect: CGRect(x: 12.6, y: 11.6, width: 9, height: 8.8), cornerRadius: 1.8, style: .continuous)
}
#endif
