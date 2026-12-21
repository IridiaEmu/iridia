// SPDX-License-Identifier: GPL-2.0-or-later
//
// 3DS touch controls, drawn with PadArt (Iridia's matte-plastic style) in a graphite and coral palette. Placed
// from CtrScreenLayout; translucent when they sit over the top screen.

#if os(iOS) && canImport(IridiaCtrCore)
import SwiftUI
import UIKit

enum CtrPalette {
  static let body = UIColor(red: 0.20, green: 0.20, blue: 0.22, alpha: 1)
  static let face = UIColor(red: 0.86, green: 0.85, blue: 0.84, alpha: 1)
  static let coral = UIColor(red: 0.90, green: 0.32, blue: 0.28, alpha: 1)
}

struct CtrKeyButton: View {
  let key: CtrKey
  let shape: PadShape
  let size: CGSize
  var base: UIColor = CtrPalette.body
  var text: String? = nil
  @ObservedObject var input: CtrInput
  @State private var down = false

  var body: some View {
    let pad = PadArt.padding(for: size)
    Color.clear
      .frame(width: size.width, height: size.height)
      .overlay {
        Image(uiImage: PadArt.shared.button(shape, size: size, base: base, text: text, pressed: down))
          .frame(width: size.width + pad * 2, height: size.height + pad * 2)
          .allowsHitTesting(false)
      }
      .contentShape(Rectangle())
      .gesture(DragGesture(minimumDistance: 0)
        .onChanged { _ in if !down { down = true; input.press(key, true); CtrHaptics.tap() } }
        .onEnded { _ in down = false; input.press(key, false) })
      .accessibilityLabel(text ?? "")
  }
}

/// A button that runs an action on the device (menu, layout, show bottom screen) instead of pressing a 3DS key.
struct CtrActionButton: View {
  let symbol: String
  let size: CGSize
  var base: UIColor = CtrPalette.body
  let label: String
  let action: () -> Void

  var body: some View {
    let pad = PadArt.padding(for: size)
    Button {
      CtrHaptics.tap()
      action()
    } label: {
      Image(uiImage: PadArt.shared.button(.circle, size: size, base: base, symbol: symbol, pressed: false))
        .frame(width: size.width + pad * 2, height: size.height + pad * 2)
        .frame(width: size.width, height: size.height)
    }
    .buttonStyle(SpringPressStyle())
    .accessibilityLabel(label)
  }
}

/// A, B, X, Y in the diamond: X top, Y left, A right, B bottom. Sliding between them works.
struct CtrFaceButtons: View {
  let size: CGSize
  @ObservedObject var input: CtrInput
  @State private var held: Set<CtrKey> = []
  private static let keys: [(CtrKey, String, CGPoint)] = [
    (.x, "X", CGPoint(x: 0.5, y: 0.18)), (.y, "Y", CGPoint(x: 0.18, y: 0.5)),
    (.a, "A", CGPoint(x: 0.82, y: 0.5)), (.b, "B", CGPoint(x: 0.5, y: 0.82)),
  ]

  var body: some View {
    let d = size.width * 0.36
    let part = CGSize(width: d, height: d)
    let pad = PadArt.padding(for: part)
    ZStack(alignment: .topLeading) {
      ForEach(Self.keys, id: \.1) { key, text, c in
        Image(uiImage: PadArt.shared.button(.circle, size: part, base: CtrPalette.face, text: text, pressed: held.contains(key)))
          .frame(width: d + pad * 2, height: d + pad * 2)
          .position(x: c.x * size.width, y: c.y * size.height)
      }
    }
    .frame(width: size.width, height: size.height)
    .contentShape(Rectangle())
    .gesture(DragGesture(minimumDistance: 0)
      .onChanged { g in set(keys(at: g.location)) }
      .onEnded { _ in set([]) })
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("A B X Y")
  }

  /// The nearest button, or two when the touch sits between neighbours (A+B, for example).
  private func keys(at p: CGPoint) -> Set<CtrKey> {
    let pts = Self.keys.map { ($0.0, hypot(p.x - $0.2.x * size.width, p.y - $0.2.y * size.height)) }.sorted { $0.1 < $1.1 }
    guard let first = pts.first, first.1 < size.width * 0.42 else { return [] }
    var out: Set<CtrKey> = [first.0]
    if pts.count > 1, pts[1].1 - first.1 < size.width * 0.07 { out.insert(pts[1].0) }
    return out
  }

  private func set(_ next: Set<CtrKey>) {
    guard next != held else { return }
    for k in held.subtracting(next) { input.press(k, false) }
    for k in next.subtracting(held) { input.press(k, true) }
    if !next.subtracting(held).isEmpty { CtrHaptics.tap() }
    held = next
  }
}

struct CtrDPad: View {
  let size: CGSize
  @ObservedObject var input: CtrInput
  @State private var mask: UInt32 = 0
  private static let dirs: [(CtrKey, Int)] = [(.up, 0), (.down, 1), (.left, 2), (.right, 3)]

  var body: some View {
    let pad = PadArt.padding(for: size)
    Color.clear
      .frame(width: size.width, height: size.height)
      .overlay {
        ZStack {
          Image(uiImage: PadArt.shared.dpad(size: size, base: CtrPalette.body))
            .frame(width: size.width + pad * 2, height: size.height + pad * 2)
          ForEach(Self.dirs, id: \.1) { k, d in
            if mask & k.bit != 0 { Image(uiImage: PadArt.shared.dpadArm(size: size, direction: d)) }
          }
        }
        .allowsHitTesting(false)
      }
      .contentShape(Rectangle())
      .gesture(DragGesture(minimumDistance: 0)
        .onChanged { g in set(direction(g.location)) }
        .onEnded { _ in set(0) })
      .accessibilityLabel("D-pad")
  }

  private func direction(_ p: CGPoint) -> UInt32 {
    let dx = p.x - size.width / 2, dy = p.y - size.height / 2
    if abs(dx) < size.width * 0.10 && abs(dy) < size.height * 0.10 { return 0 }
    var m: UInt32 = 0
    if abs(dx) > abs(dy) * 0.42 { m |= dx < 0 ? CtrKey.left.bit : CtrKey.right.bit }
    if abs(dy) > abs(dx) * 0.42 { m |= dy < 0 ? CtrKey.up.bit : CtrKey.down.bit }
    return m
  }

  private func set(_ m: UInt32) {
    guard m != mask else { return }
    for (k, _) in Self.dirs where (mask & k.bit != 0) != (m & k.bit != 0) { input.press(k, m & k.bit != 0) }
    if m & ~mask != 0 { CtrHaptics.tap() }
    mask = m
  }
}

/// The Circle Pad (or the small C-Stick): drag from anywhere on it.
struct CtrStick: View {
  let size: CGSize
  @Binding var value: CGPoint
  @State private var knob = CGSize.zero

  var body: some View {
    let cap = CGSize(width: size.width * 0.6, height: size.height * 0.6)
    let pad = PadArt.padding(for: cap)
    let radius = size.width * 0.34
    ZStack {
      Image(uiImage: PadArt.shared.stickWell(size: size))
      Image(uiImage: PadArt.shared.stickCap(size: cap, base: CtrPalette.face, pressed: false))
        .frame(width: cap.width + pad * 2, height: cap.height + pad * 2)
        .offset(knob)
    }
    .frame(width: size.width, height: size.height)
    .contentShape(Circle())
    .gesture(DragGesture(minimumDistance: 0)
      .onChanged { g in
        var t = g.translation
        let len = hypot(t.width, t.height)
        if len > radius { t = CGSize(width: t.width / len * radius, height: t.height / len * radius) }
        knob = t
        value = CGPoint(x: t.width / radius, y: -t.height / radius)
      }
      .onEnded { _ in
        knob = .zero
        value = .zero
      })
  }
}

struct CtrTouchControls: View {
  let layout: CtrScreenLayout
  @ObservedObject var input: CtrInput
  let onMenu: () -> Void
  let onLayout: () -> Void
  let onShowBottom: () -> Void

  var body: some View {
    ZStack(alignment: .topLeading) {
      Group {
        if !input.controllerConnected {
          place(.circlePad) { CtrStick(size: $0, value: Binding(get: { input.circlePad }, set: { input.circlePad = $0 })) }
          place(.cStick) { CtrStick(size: $0, value: Binding(get: { input.cStick }, set: { input.cStick = $0 })) }
          place(.dpad) { CtrDPad(size: $0, input: input) }
          place(.faceButtons) { CtrFaceButtons(size: $0, input: input) }
          place(.l) { CtrKeyButton(key: .l, shape: .capsule, size: $0, text: "L", input: input) }
          place(.r) { CtrKeyButton(key: .r, shape: .capsule, size: $0, text: "R", input: input) }
          place(.zl) { CtrKeyButton(key: .zl, shape: .capsule, size: $0, text: "ZL", input: input) }
          place(.zr) { CtrKeyButton(key: .zr, shape: .capsule, size: $0, text: "ZR", input: input) }
          place(.start) { CtrKeyButton(key: .start, shape: .capsule, size: $0, text: "START", input: input) }
          place(.select) { CtrKeyButton(key: .select, shape: .capsule, size: $0, text: "SELECT", input: input) }
        }
      }
      .opacity(layout.controlsOverTop ? 0.6 : 1)
      place(.home) { CtrActionButton(symbol: "house.fill", size: $0, base: CtrPalette.coral, label: CL("Menu"), action: onMenu) }
      place(.layout) { CtrActionButton(symbol: "rectangle.split.2x1", size: $0, label: CL("Change layout"), action: onLayout) }
      place(.showBottom) { CtrActionButton(symbol: "rectangle.bottomhalf.inset.filled", size: $0, label: CL("Show the bottom screen"), action: onShowBottom) }
    }
  }

  @ViewBuilder private func place<V: View>(_ c: CtrControl, @ViewBuilder _ content: (CGSize) -> V) -> some View {
    if let r = layout.controls[c] {
      content(r.size).frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
    }
  }
}
#endif
