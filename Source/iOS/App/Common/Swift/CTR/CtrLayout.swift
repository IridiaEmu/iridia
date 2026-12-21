// SPDX-License-Identifier: GPL-2.0-or-later
//
// Where the two 3DS screens and the touch controls go. Pure geometry, so tests can check every layout: both
// screens keep their shape (top 400x240, bottom 320x240), nothing leaves the safe area, and no control covers the
// bottom screen (a touch there always reaches the game).

#if os(iOS) && canImport(IridiaCtrCore)
import CoreGraphics

enum CtrLayoutMode: String, CaseIterable, Codable {
  /// Landscape: both screens next to each other at the same scale.
  case sideBySide
  /// Landscape: the top screen as large as it fits, the bottom screen small beside it.
  case largeTop
  /// Landscape: only the top screen; a button shows the bottom screen over it.
  case topOnly
}

enum CtrControl: String, CaseIterable {
  case circlePad, dpad, faceButtons, cStick, l, r, zl, zr, start, select, home, layout, showBottom
}

/// Moves (as a share of the screen's width and height, so they fit any size) and sizes for each control, kept
/// apart for portrait and for each landscape layout.
struct CtrLayoutEdits: Codable, Equatable {
  struct Edit: Codable, Equatable {
    var dx: CGFloat = 0
    var dy: CGFloat = 0
    var scale: CGFloat = 1
  }

  static let minScale: CGFloat = 0.6
  static let maxScale: CGFloat = 1.8

  var controls: [String: Edit] = [:]

  static func storageKey(portrait: Bool, mode: CtrLayoutMode) -> String {
    portrait ? "ctrControls.portrait" : "ctrControls.\(mode.rawValue)"
  }
}

struct CtrScreenLayout: Equatable {
  var top: CGRect?
  var bottom: CGRect?
  var controls: [CtrControl: CGRect]
  /// Controls drawn over the top screen (translucent); never over the bottom screen.
  var controlsOverTop: Bool

  static let topAspect: CGFloat = 400.0 / 240.0
  static let bottomAspect: CGFloat = 320.0 / 240.0

  struct Safe: Equatable {
    var top: CGFloat = 0, left: CGFloat = 0, bottom: CGFloat = 0, right: CGFloat = 0
  }

  /// - Parameters:
  ///   - swap: the bottom screen takes the top screen's place and the other way round.
  ///   - bottomShown: in `.topOnly`, the bottom screen is open over the top one.
  ///   - external: the top screen is on an external display; only the bottom screen is on the device.
  ///   - division: the hinge of a foldable while it divides the screen.
  static func compute(size: CGSize, safe: Safe, mode: CtrLayoutMode, swap: Bool, bottomShown: Bool = false,
                      external: Bool = false, isPad: Bool, division: CGRect? = nil) -> CtrScreenLayout {
    if let division, let split = hingeSplit(size: size, safe: safe, swap: swap, external: external, division: division) {
      return split
    }
    let area = CGRect(x: safe.left, y: safe.top, width: size.width - safe.left - safe.right,
                      height: size.height - safe.top - safe.bottom)
    return size.width < size.height
      ? portrait(area, size: size, swap: swap, external: external, isPad: isPad)
      : landscape(area, mode: mode, swap: swap, bottomShown: bottomShown, external: external, isPad: isPad)
  }

  /// The top screen on an external display: as large as it fits, centred.
  static func externalTop(in size: CGSize) -> CGRect { fit(topAspect, in: CGRect(origin: .zero, size: size)) }

  private static func fit(_ aspect: CGFloat, in r: CGRect) -> CGRect {
    guard r.width > 0, r.height > 0 else { return .zero }
    let w = min(r.width, r.height * aspect), h = w / aspect
    return CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h)
  }

  // MARK: Portrait: screens stacked at the top, controls below.

  private static func portrait(_ a: CGRect, size: CGSize, swap: Bool, external: Bool, isPad: Bool) -> CtrScreenLayout {
    let maxW = isPad ? min(a.width, 640) : a.width
    // Controls need at least this much height under the screens.
    let controlsH = max(220, a.height * (isPad ? 0.30 : 0.34))
    var top: CGRect?, bottom: CGRect
    let gap: CGFloat = isPad ? 10 : 4
    if external {
      bottom = fit(bottomAspect, in: CGRect(x: a.midX - maxW / 2, y: a.minY + 8, width: maxW, height: a.height - controlsH - 8))
    } else {
      // Both at the same scale, unless that leaves too little room for the controls.
      let roomH = a.height - controlsH - gap
      var scale = min(maxW / 400, roomH / 480)
      if scale * 400 < maxW * 0.9 { scale = min(maxW / 400, roomH / 480 * 1.0) }
      let tw = 400 * scale, bw = 320 * scale, h = 240 * scale
      let first = CGRect(x: a.midX - tw / 2, y: a.minY, width: tw, height: h)
      let second = CGRect(x: a.midX - bw / 2, y: first.maxY + gap, width: bw, height: h)
      if swap {
        top = CGRect(x: a.midX - tw / 2, y: second.minY, width: tw, height: h)
        bottom = CGRect(x: a.midX - bw / 2, y: a.minY, width: bw, height: h)
      } else {
        top = first
        bottom = second
      }
    }
    let screensBottom = max(top?.maxY ?? 0, bottom.maxY)
    let region = CGRect(x: a.minX, y: screensBottom + gap, width: a.width, height: a.maxY - screensBottom - gap)
    return CtrScreenLayout(top: top, bottom: bottom, controls: portraitControls(region, full: a, isPad: isPad), controlsOverTop: false)
  }

  private static func portraitControls(_ r: CGRect, full: CGRect, isPad: Bool) -> [CtrControl: CGRect] {
    let u = min(r.width / 390, r.height / 300, isPad ? 1.5 : 1.15)
    let side: CGFloat = 18 * u
    let pad = 112 * u, dpad = 98 * u, face = 128 * u, nub = 48 * u
    let shoulderW = 74 * u, shoulderH = 32 * u, zW = 52 * u
    let small = CGSize(width: 64 * u, height: 26 * u)
    var c: [CtrControl: CGRect] = [:]
    let y0 = r.minY + 4 * u
    c[.l] = CGRect(x: r.minX + side, y: y0, width: shoulderW, height: shoulderH)
    c[.zl] = CGRect(x: r.minX + side + shoulderW + 8 * u, y: y0, width: zW, height: shoulderH)
    c[.r] = CGRect(x: r.maxX - side - shoulderW, y: y0, width: shoulderW, height: shoulderH)
    c[.zr] = CGRect(x: r.maxX - side - shoulderW - 8 * u - zW, y: y0, width: zW, height: shoulderH)
    let rowY = y0 + shoulderH + 10 * u
    c[.circlePad] = CGRect(x: r.minX + side, y: rowY, width: pad, height: pad)
    c[.dpad] = CGRect(x: r.minX + side + (pad - dpad) / 2, y: rowY + pad + 4 * u, width: dpad, height: dpad)
    c[.faceButtons] = CGRect(x: r.maxX - side - face, y: rowY + 6 * u, width: face, height: face)
    c[.cStick] = CGRect(x: r.maxX - side - face - nub * 0.6, y: rowY - 4 * u, width: nub, height: nub)
    let midX = r.midX
    c[.home] = CGRect(x: midX - 22 * u, y: rowY + face + 30 * u, width: 44 * u, height: 44 * u)
    c[.select] = CGRect(x: midX - small.width - 8 * u, y: rowY + face - 8 * u, width: small.width, height: small.height)
    c[.start] = CGRect(x: midX + 8 * u, y: rowY + face - 8 * u, width: small.width, height: small.height)
    c[.layout] = CGRect(x: midX - 22 * u, y: rowY + 14 * u, width: 44 * u, height: 44 * u)
    // Centre the controls in the space under the screens (tall phones would otherwise leave a band at the bottom).
    let used = c.values.reduce(CGRect.null) { $0.union($1) }
    let slack = r.maxY - used.maxY
    if slack > 0 { c = c.mapValues { $0.offsetBy(dx: 0, dy: slack / 2) } }
    return clamp(c, to: full)
  }

  // MARK: Landscape: control columns at the sides, screens between (or under, translucent, for the top screen).

  private static func landscape(_ a: CGRect, mode: CtrLayoutMode, swap: Bool, bottomShown: Bool, external: Bool,
                                isPad: Bool) -> CtrScreenLayout {
    // Large top (not swapped) keeps the small bottom screen in a wider right column.
    let smallInColumn = mode == .largeTop && !swap && !external
    // The small bottom screen must stay wide enough to touch.
    let colW = smallInColumn ? max(min(a.width * (isPad ? 0.20 : 0.28), 300), 168) : min(a.width * (isPad ? 0.16 : 0.21), 230)
    let left = CGRect(x: a.minX, y: a.minY, width: colW, height: a.height)
    let right = CGRect(x: a.maxX - colW, y: a.minY, width: colW, height: a.height)
    let middle = CGRect(x: left.maxX, y: a.minY, width: a.width - colW * 2, height: a.height)
    var c = landscapeControls(left: left, right: right, isPad: isPad)
    var top: CGRect?, bottom: CGRect?
    var over = false
    if external {
      bottom = fit(bottomAspect, in: middle.insetBy(dx: 6, dy: 6))
    } else {
      switch mode {
      case .sideBySide:
        let scale = min(middle.width / 724, middle.height / 240)
        let stackedScale = min(middle.width / 400, middle.height / 484)
        // On a nearly square screen (an iPhone Duo folded, turned) side by side leaves the bottom screen too small
        // to touch, so the screens go one above the other.
        if scale * 320 < 160 && stackedScale > scale {
          let tw = 400 * stackedScale, bw = 320 * stackedScale, h = 240 * stackedScale
          let y0 = middle.midY - (h * 2 + 4) / 2
          let first = CGRect(x: middle.midX - (swap ? bw : tw) / 2, y: y0, width: swap ? bw : tw, height: h)
          let second = CGRect(x: middle.midX - (swap ? tw : bw) / 2, y: first.maxY + 4, width: swap ? tw : bw, height: h)
          top = swap ? second : first
          bottom = swap ? first : second
          break
        }
        let tw = 400 * scale, bw = 320 * scale, h = 240 * scale, total = tw + bw + 4 * scale
        let x0 = middle.midX - total / 2, y = middle.midY - h / 2
        let first = CGRect(x: x0, y: y, width: swap ? bw : tw, height: h)
        let second = CGRect(x: first.maxX + 4 * scale, y: y, width: swap ? tw : bw, height: h)
        top = swap ? second : first
        bottom = swap ? first : second
      case .largeTop where swap:
        // The bottom screen large between the control columns, the top screen small over the right column.
        bottom = fit(bottomAspect, in: middle)
        let rTop = (c[.r]?.maxY ?? a.minY) + 6
        top = fit(topAspect, in: CGRect(x: right.minX + 4, y: rTop, width: right.width - 8, height: right.height * 0.3))
        over = true
      case .largeTop:
        // The top screen as large as it fits left of the right column (the left controls sit on it, translucent);
        // the bottom screen in the right column under R, with the face buttons below it.
        top = fit(topAspect, in: CGRect(x: a.minX, y: a.minY, width: right.minX - a.minX - 4, height: a.height))
        let rTop = (c[.r]?.maxY ?? a.minY) + 6
        let small = fit(bottomAspect, in: CGRect(x: right.minX + 4, y: rTop, width: right.width - 8, height: a.height))
        let b = CGRect(x: small.minX, y: rTop, width: small.width, height: small.height)
        bottom = b
        if let f = c[.faceButtons] {
          let face = CGRect(x: right.midX - f.width / 2, y: min(b.maxY + 8, a.maxY - f.height - (c[.start]?.height ?? 0) - 16),
                            width: f.width, height: f.height)
          c[.faceButtons] = face
          if let n = c[.cStick] { c[.cStick] = CGRect(x: right.minX - n.width - 4, y: face.minY, width: n.width, height: n.height) }
        }
        over = true
      case .topOnly:
        top = fit(topAspect, in: a)
        over = true
        if bottomShown {
          let w = min(middle.width - 8, a.height * 0.62 * bottomAspect)
          bottom = CGRect(x: middle.midX - w / 2, y: a.maxY - w / bottomAspect - 6, width: w, height: w / bottomAspect)
        }
        c[.showBottom] = CGRect(x: middle.midX - 22, y: a.minY + 6, width: 44, height: 44)
      }
    }
    return CtrScreenLayout(top: top, bottom: bottom, controls: clamp(c, to: a), controlsOverTop: over)
  }

  private static func landscapeControls(left: CGRect, right: CGRect, isPad: Bool) -> [CtrControl: CGRect] {
    let u = min(left.width / 200, left.height / 360, isPad ? 1.4 : 1.1)
    let pad = 112 * u, dpad = 96 * u, face = 126 * u, nub = 46 * u
    let shoulderW = 70 * u, shoulderH = 30 * u, zW = 48 * u
    let small = CGSize(width: 58 * u, height: 24 * u), round = 38 * u
    var c: [CtrControl: CGRect] = [:]
    c[.l] = CGRect(x: left.minX + 10 * u, y: left.minY + 6 * u, width: shoulderW, height: shoulderH)
    c[.zl] = CGRect(x: left.minX + 18 * u + shoulderW, y: left.minY + 6 * u, width: zW, height: shoulderH)
    c[.r] = CGRect(x: right.maxX - 10 * u - shoulderW, y: right.minY + 6 * u, width: shoulderW, height: shoulderH)
    c[.zr] = CGRect(x: right.maxX - 18 * u - shoulderW - zW, y: right.minY + 6 * u, width: zW, height: shoulderH)
    c[.circlePad] = CGRect(x: left.midX - pad / 2, y: left.midY - pad * 0.95, width: pad, height: pad)
    c[.dpad] = CGRect(x: left.midX - dpad / 2, y: left.midY + 14 * u, width: dpad, height: dpad)
    c[.faceButtons] = CGRect(x: right.midX - face / 2, y: right.midY - face * 0.25, width: face, height: face)
    c[.cStick] = CGRect(x: right.minX + 6 * u, y: right.midY - face * 0.25 - nub - 2 * u, width: nub, height: nub)
    // Bottom rows: Select and the layout button on the left, the menu button and Start on the right.
    let rowY = left.maxY - max(small.height, round) - 8 * u
    let select = CGRect(x: left.midX - (small.width + round + 10 * u) / 2, y: rowY + (round - small.height) / 2,
                        width: small.width, height: small.height)
    c[.select] = select
    c[.layout] = CGRect(x: select.maxX + 10 * u, y: rowY, width: round, height: round)
    let home = CGRect(x: right.midX - (small.width + round + 10 * u) / 2, y: rowY, width: round, height: round)
    c[.home] = home
    c[.start] = CGRect(x: home.maxX + 10 * u, y: rowY + (round - small.height) / 2, width: small.width, height: small.height)
    return c
  }

  // MARK: Foldable: one screen on each side of the hinge.

  /// Nil when the hinge isn't on the screen or a side is too small. A sideways hinge is the 3DS's own shape: the
  /// first screen above it, the other between the control columns below. An upright hinge puts a screen at the top
  /// of each side with that hand's controls under it.
  static func hingeSplit(size: CGSize, safe: Safe, swap: Bool, external: Bool, division: CGRect) -> CtrScreenLayout? {
    let a = CGRect(x: safe.left, y: safe.top, width: size.width - safe.left - safe.right,
                   height: size.height - safe.top - safe.bottom)
    guard !division.isEmpty, a.intersects(division) else { return nil }
    let gap: CGFloat = 8
    let upright = division.height >= division.width
    let first: CGRect, second: CGRect
    if upright {
      first = CGRect(x: a.minX, y: a.minY, width: division.minX - gap - a.minX, height: a.height)
      second = CGRect(x: division.maxX + gap, y: a.minY, width: a.maxX - division.maxX - gap, height: a.height)
    } else {
      first = CGRect(x: a.minX, y: a.minY, width: a.width, height: division.minY - gap - a.minY)
      second = CGRect(x: a.minX, y: division.maxY + gap, width: a.width, height: a.maxY - division.maxY - gap)
    }
    guard min(first.width, first.height, second.width, second.height) >= 200 else { return nil }
    // The screen in the first half, and the one in the second (with an external display only the bottom screen
    // stays on the device, in the second half).
    let firstIsBottom = swap && !external
    func aspect(_ bottom: Bool) -> CGFloat { bottom ? bottomAspect : topAspect }

    var top: CGRect?, bottom: CGRect?
    var c: [CtrControl: CGRect]
    if upright {
      func atTop(_ bottom: Bool, in r: CGRect) -> CGRect {
        let s = fit(aspect(bottom), in: CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height * 0.55))
        return CGRect(x: s.minX, y: r.minY, width: s.width, height: s.height)
      }
      let one = external ? nil : atTop(firstIsBottom, in: first)
      let two = atTop(external || !firstIsBottom, in: second)
      if external { bottom = two } else if firstIsBottom { bottom = one; top = two } else { top = one; bottom = two }
      let leftY = (one?.maxY ?? first.minY) + gap, rightY = two.maxY + gap
      c = landscapeControls(left: CGRect(x: first.minX, y: leftY, width: first.width, height: first.maxY - leftY),
                            right: CGRect(x: second.minX, y: rightY, width: second.width, height: second.maxY - rightY),
                            isPad: false)
    } else {
      let colW = min(second.width * 0.24, 230)
      let left = CGRect(x: second.minX, y: second.minY, width: colW, height: second.height)
      let right = CGRect(x: second.maxX - colW, y: second.minY, width: colW, height: second.height)
      let middle = CGRect(x: left.maxX, y: second.minY, width: second.width - colW * 2, height: second.height)
      let lower = fit(aspect(external || !firstIsBottom), in: middle.insetBy(dx: 4, dy: 4))
      if external {
        bottom = lower
      } else {
        let upper = fit(aspect(firstIsBottom), in: first)
        if firstIsBottom { bottom = upper; top = lower } else { top = upper; bottom = lower }
      }
      c = landscapeControls(left: left, right: right, isPad: false)
    }
    return CtrScreenLayout(top: top, bottom: bottom, controls: clamp(c, to: a), controlsOverTop: false)
  }

  private static func clamp(_ c: [CtrControl: CGRect], to a: CGRect) -> [CtrControl: CGRect] {
    c.mapValues { r in
      var r = r
      r.origin.x = min(max(r.minX, a.minX), a.maxX - r.width)
      r.origin.y = min(max(r.minY, a.minY), a.maxY - r.height)
      return r
    }
  }

  /// The player's moves and sizes from Edit Layout. A control that would end up over the bottom screen or
  /// outside the safe area keeps its place, so touches on the bottom screen always reach the game.
  func applying(_ edits: CtrLayoutEdits, size: CGSize, safe: Safe) -> CtrScreenLayout {
    guard !edits.controls.isEmpty else { return self }
    let area = CGRect(x: safe.left, y: safe.top, width: size.width - safe.left - safe.right,
                      height: size.height - safe.top - safe.bottom)
    var out = self
    for (control, r) in controls {
      guard let e = edits.controls[control.rawValue] else { continue }
      let scale = min(max(e.scale, CtrLayoutEdits.minScale), CtrLayoutEdits.maxScale)
      let w = r.width * scale, h = r.height * scale
      let moved = CGRect(x: r.midX + e.dx * size.width - w / 2, y: r.midY + e.dy * size.height - h / 2, width: w, height: h)
      guard area.contains(moved), !(bottom?.intersects(moved) ?? false) else { continue }
      out.controls[control] = moved
    }
    return out
  }

  /// A point in the bottom screen's view to the 3DS touch screen, 0...1 on each axis.
  static func touch(_ p: CGPoint, in size: CGSize) -> CGPoint? {
    guard size.width > 0, size.height > 0, p.x >= 0, p.y >= 0, p.x <= size.width, p.y <= size.height else { return nil }
    return CGPoint(x: p.x / size.width, y: p.y / size.height)
  }
}
#endif
