// SPDX-License-Identifier: GPL-2.0-or-later
//
// gc-emu: the 3DS controls screen: which game controller button plays each 3DS button, the touch controls'
// look, and the background behind them when the device is upright.

#if os(iOS) && canImport(IridiaCtrCore)
import GCControlsCore
import GameController
import SwiftUI

/// A button on a game controller, by where it sits rather than the letter printed on it.
enum CtrPadButton: String, CaseIterable, Codable, Identifiable {
  case south, east, north, west, l1, r1, l2, r2, menu, options, l3, r3, none

  var id: String { rawValue }

  var symbol: String {
    switch self {
    case .south: "circle.grid.cross.down.filled"
    case .east: "circle.grid.cross.right.filled"
    case .north: "circle.grid.cross.up.filled"
    case .west: "circle.grid.cross.left.filled"
    case .l1: "l1.rectangle.roundedbottom"
    case .r1: "r1.rectangle.roundedbottom"
    case .l2: "l2.rectangle.roundedtop"
    case .r2: "r2.rectangle.roundedtop"
    case .menu: "line.3.horizontal.circle"
    case .options: "ellipsis.circle"
    case .l3: "l.joystick.press.down"
    case .r3: "r.joystick.press.down"
    case .none: "minus"
    }
  }

  var title: String {
    switch self {
    case .south: CL("Bottom face button")
    case .east: CL("Right face button")
    case .north: CL("Top face button")
    case .west: CL("Left face button")
    case .l1: "L1"
    case .r1: "R1"
    case .l2: "L2"
    case .r2: "R2"
    case .menu: CL("Menu button")
    case .options: CL("Options button")
    case .l3: CL("Left stick press")
    case .r3: CL("Right stick press")
    case .none: L("None")
    }
  }

  func isPressed(_ g: GCExtendedGamepad) -> Bool {
    switch self {
    case .south: g.buttonA.isPressed
    case .east: g.buttonB.isPressed
    case .north: g.buttonY.isPressed
    case .west: g.buttonX.isPressed
    case .l1: g.leftShoulder.isPressed
    case .r1: g.rightShoulder.isPressed
    case .l2: g.leftTrigger.isPressed
    case .r2: g.rightTrigger.isPressed
    case .menu: g.buttonMenu.isPressed
    case .options: g.buttonOptions?.isPressed == true
    case .l3: g.leftThumbstickButton?.isPressed == true
    case .r3: g.rightThumbstickButton?.isPressed == true
    case .none: false
    }
  }
}

/// Which controller button plays each 3DS button. By default each face button plays the 3DS button with the same
/// letter (an Xbox controller's A plays A); players can choose the 3DS's own places instead (A on the right).
struct CtrButtonMap: Codable, Equatable {
  static let keys: [CtrKey] = [.a, .b, .x, .y, .l, .r, .zl, .zr, .start, .select]
  /// The 3DS's places: A on the right, B at the bottom.
  static let standard: [CtrKey: CtrPadButton] = [.a: .east, .b: .south, .x: .north, .y: .west, .l: .l1, .r: .r1,
                                              .zl: .l2, .zr: .r2, .start: .menu, .select: .options]
  /// Same letters on Xbox-style controllers: A at the bottom, B on the right.
  static let letters: [CtrKey: CtrPadButton] = standard.merging([.a: .south, .b: .east, .x: .west, .y: .north]) { $1 }

  var buttons: [Int: CtrPadButton] = [:]
  /// Nil (the default) matches the letters; false uses the 3DS's places.
  var matchLetters: Bool?

  /// `nintendo`: a Nintendo controller, whose letters already sit where the 3DS's do.
  func button(for key: CtrKey, nintendo: Bool = Self.firstIsNintendo) -> CtrPadButton {
    if let chosen = buttons[key.rawValue] { return chosen }
    let table = matchLetters != false && !nintendo ? Self.letters : Self.standard
    return table[key] ?? .none
  }

  static func isNintendo(_ c: GCController) -> Bool {
    let name = "\(c.vendorName ?? "") \(c.productCategory)".lowercased()
    return name.contains("nintendo") || name.contains("switch") || name.contains("joy-con")
  }

  static var firstIsNintendo: Bool { GCController.controllers().first.map(isNintendo) ?? false }

  private static let storageKey = "ctrButtonMap"

  static func load() -> CtrButtonMap {
    guard let d = UserDefaults.standard.data(forKey: storageKey), let m = try? JSONDecoder().decode(CtrButtonMap.self, from: d) else {
      return CtrButtonMap()
    }
    return m
  }

  func save() {
    if self == CtrButtonMap() { UserDefaults.standard.removeObject(forKey: Self.storageKey); return }
    if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: Self.storageKey) }
  }
}

extension CtrKey {
  var title: String {
    switch self {
    case .a: "A"
    case .b: "B"
    case .x: "X"
    case .y: "Y"
    case .l: "L"
    case .r: "R"
    case .zl: "ZL"
    case .zr: "ZR"
    case .start: "START"
    case .select: "SELECT"
    case .up: "↑"
    case .down: "↓"
    case .left: "←"
    case .right: "→"
    }
  }
}

private struct CtrButtonRow: View {
  let key: CtrKey
  @Binding var map: CtrButtonMap

  private var choice: Binding<CtrPadButton> {
    Binding(get: { map.button(for: key) }, set: { map.buttons[key.rawValue] = $0 })
  }

  var body: some View {
    Picker(selection: choice) {
      ForEach(CtrPadButton.allCases) { (b: CtrPadButton) in
        Label(b.title, systemImage: b.symbol).tag(b)
      }
    } label: {
      Text(key.title).font(.system(.body, design: .rounded).weight(.semibold))
    }
    .pickerStyle(.menu)
  }
}

/// Opacity of the 3DS touch controls, 0.15...1.
let ctrTouchOpacityKey = "ctrTouchOpacity"

struct CtrControllersView: View {
  @State private var map = CtrButtonMap.load()
  @AppStorage(ctrTouchOpacityKey) private var touchOpacity = 1.0
  @AppStorage("iridia_haptics") private var haptics = true
  @State private var connected = GCController.controllers().first?.vendorName
  @Environment(\.dismiss) private var dismiss
  /// Pushed from the game's menu, which already has the navigation bar and Done.
  var pushed = false

  var body: some View {
    if pushed {
      list
    } else {
      NavigationStack {
        list.toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("Done")) { dismiss() } } }
      }
    }
  }

  private var list: some View {
    List {
      Section {
        Picker(CL("Face buttons"), selection: Binding(get: { map.matchLetters != false },
                                                      set: { map.matchLetters = $0 ? nil : false; map.buttons = [:] })) {
          Text(CL("Same letters as my controller")).tag(true)
          Text(CL("Same places as on a 3DS")).tag(false)
        }
        .pickerStyle(.inline)
        .labelsHidden()
      } header: {
        Text(CL("Face buttons"))
      } footer: {
        Text(CL("Same letters: the button marked A plays A. Same places: the right button plays A, like on a 3DS."))
      }
      Section {
        ForEach(CtrButtonMap.keys, id: \.rawValue) { key in
          CtrButtonRow(key: key, map: $map)
        }
        if map != CtrButtonMap() {
          Button(L("Reset")) { map = CtrButtonMap() }
        }
      } header: {
        Text(CL("3DS buttons"))
      } footer: {
        Text(CL("The D-Pad, Circle Pad and C-Stick are the controller's D-Pad, left stick and right stick. Press Menu and Options together to open the menu."))
      }
      if let connected {
        Section { LabeledContent(L("Game Controllers"), value: connected) }
      }
      Section(L("Controls")) {
        Toggle(L("Button vibration"), isOn: $haptics)
        VStack(alignment: .leading) {
          Text(L("Touch controls visibility"))
          Slider(value: $touchOpacity, in: 0.15...1)
        }
        Text(CL("To move or resize the touch controls, open the menu during a game and choose Edit Layout."))
          .font(.footnote).foregroundStyle(.secondary)
        PadBackdropRow(console: .threeDS)
      }
    }
    .navigationTitle(L("Game Controllers"))
    .navigationBarTitleDisplayMode(.inline)
    .foregroundStyle(CtrTheme.ink)
    .ctrScreen()
    .onChange(of: map) { _, m in m.save(); CtrInput.shared.map = m }
    .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidConnect)) { _ in
      connected = GCController.controllers().first?.vendorName
    }
  }
}
extension CtrControl {
  /// The hollow under each control in the upright background.
  var wellShape: SkinShape {
    switch self {
    case .circlePad, .cStick: .stick
    case .dpad: .dpad
    case .faceButtons, .home, .layout, .showBottom: .circle
    case .l, .r, .zl, .zr, .start, .select: .pill
    }
  }
}
#endif
