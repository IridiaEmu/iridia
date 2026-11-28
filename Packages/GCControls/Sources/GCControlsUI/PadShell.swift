// SPDX-License-Identifier: GPL-2.0-or-later
//
// The portrait controller shell for every console: one renderer, different finishes.

import GCControlsCore
import UIKit

/// The colors and finish of a portrait controller shell.
public struct ShellStyle: Equatable, Hashable, Sendable {
  public var top: String
  public var bottom: String
  public var highlight: String
  /// A soft sheen across the top of the shell (0 = none).
  public var gloss: Double
  /// How much the edges darken.
  public var shade: Double
  public var grain: Double

  public init(top: String, bottom: String, highlight: String, gloss: Double = 0, shade: Double = 0.30, grain: Double = 0.06) {
    self.top = top; self.bottom = bottom; self.highlight = highlight
    self.gloss = gloss; self.shade = shade; self.grain = grain
  }

  /// The skin's own shell (the GameCube purple for the built-in skin).
  public init(palette: SkinPalette) {
    self.init(top: palette.backgroundTop, bottom: palette.backgroundBottom, highlight: palette.glassHighlight)
  }

  public static let purple = ShellStyle(palette: BuiltinSkins.default.palette)
  public static let white = ShellStyle(top: "#F7F7FA", bottom: "#D9DAE1", highlight: "#FFFFFF", gloss: 0.55, shade: 0.13, grain: 0.05)
  public static let black = ShellStyle(top: "#2B2C31", bottom: "#0D0D10", highlight: "#C8CCD8", gloss: 0.12, shade: 0.30, grain: 0.06)

  var cacheKey: String { "\(top)\(bottom)\(highlight)\(gloss)\(shade)\(grain)" }
}

@MainActor
public enum PadShell {
  private static let renderer = SkinRenderer(skin: BuiltinSkins.default)
  private static var cache: [String: UIImage] = [:]

  /// The shell for controls placed at `wells` (in the shell's own coordinates), with rounded top corners.
  /// Cached by size, style and well positions, so a caller can ask on every layout pass.
  public static func image(size: CGSize, scale: CGFloat, cornerRadius: CGFloat = 28,
                           wells: [(SkinShape, CGRect)], style: ShellStyle) -> UIImage {
    let key = "\(Int(size.width))x\(Int(size.height))@\(Int(scale))|\(Int(cornerRadius))|\(style.cacheKey)|"
      + wells.map { "\($0.0.rawValue)\(Int($0.1.minX)),\(Int($0.1.minY)),\(Int($0.1.width)),\(Int($0.1.height))" }.joined(separator: ";")
    if let hit = cache[key] { return hit }
    let image = renderer.shellImage(size: size, scale: scale, cornerRadius: cornerRadius, wells: wells, style: style)
    if cache.count > 8 { cache.removeAll() }
    cache[key] = image
    return image
  }
}
