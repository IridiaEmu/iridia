// SPDX-License-Identifier: GPL-2.0-or-later
//
// gc-emu: Edit Layout for 3DS. Over the paused game, every touch control can be dragged and pinched; each
// orientation and landscape layout keeps its own arrangement.

#if os(iOS) && canImport(IridiaCtrCore)
import SwiftUI

extension CtrLayoutEdits {
  static func load(portrait: Bool, mode: CtrLayoutMode) -> CtrLayoutEdits {
    guard let d = UserDefaults.standard.data(forKey: storageKey(portrait: portrait, mode: mode)),
          let e = try? JSONDecoder().decode(CtrLayoutEdits.self, from: d) else { return CtrLayoutEdits() }
    return e
  }

  func save(portrait: Bool, mode: CtrLayoutMode) {
    let key = Self.storageKey(portrait: portrait, mode: mode)
    if controls.isEmpty { UserDefaults.standard.removeObject(forKey: key); return }
    if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: key) }
  }
}

struct CtrLayoutEditor: View {
  /// The layout before the player's edits.
  let base: CtrScreenLayout
  let size: CGSize
  let safe: CtrScreenLayout.Safe
  @Binding var edits: CtrLayoutEdits
  let onDone: () -> Void
  @State private var dragging: CtrControl?
  @State private var start = CtrLayoutEdits.Edit()

  var body: some View {
    let shown = base.applying(edits, size: size, safe: safe)
    ZStack(alignment: .topLeading) {
      Color.black.opacity(0.35)
      ForEach(Array(shown.controls.keys).sorted { $0.rawValue < $1.rawValue }, id: \.self) { control in
        if let r = shown.controls[control] {
          RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color.white.opacity(dragging == control ? 0.28 : 0.12))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
              .strokeBorder(CtrTheme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
            .frame(width: r.width, height: r.height)
            .contentShape(Rectangle())
            .gesture(move(control).simultaneously(with: resize(control)))
            .offset(x: r.minX, y: r.minY)
        }
      }
      toolbar
        .frame(maxWidth: .infinity)
        .offset(y: max(safe.top, 12) + 8)
    }
    .ignoresSafeArea()
  }

  private func edit(_ c: CtrControl) -> CtrLayoutEdits.Edit { edits.controls[c.rawValue] ?? .init() }

  private func move(_ c: CtrControl) -> some Gesture {
    DragGesture(minimumDistance: 2)
      .onChanged { v in
        if dragging != c { dragging = c; start = edit(c) }
        var e = edit(c)
        e.dx = start.dx + v.translation.width / max(size.width, 1)
        e.dy = start.dy + v.translation.height / max(size.height, 1)
        edits.controls[c.rawValue] = e
      }
      .onEnded { _ in dragging = nil }
  }

  private func resize(_ c: CtrControl) -> some Gesture {
    MagnifyGesture()
      .onChanged { v in
        if dragging != c { dragging = c; start = edit(c) }
        var e = edit(c)
        e.scale = min(max(start.scale * v.magnification, CtrLayoutEdits.minScale), CtrLayoutEdits.maxScale)
        edits.controls[c.rawValue] = e
      }
      .onEnded { _ in dragging = nil }
  }

  private var toolbar: some View {
    VStack(spacing: 8) {
      HStack(spacing: 8) {
        Button { edits = CtrLayoutEdits() } label: { Label(L("Reset"), systemImage: "arrow.counterclockwise") }
          .buttonStyle(.bordered)
        Button(action: onDone) { Label(L("Done"), systemImage: "checkmark") }
          .buttonStyle(.borderedProminent)
      }
      .padding(8)
      .background(.ultraThinMaterial, in: Capsule())
      Text(L("Drag a control to move it. Pinch to resize it."))
        .font(.caption)
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(.ultraThinMaterial, in: Capsule())
    }
    .tint(CtrTheme.accent)
  }
}
#endif
