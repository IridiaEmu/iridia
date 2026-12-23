// SPDX-License-Identifier: GPL-2.0-or-later
//
// 3DS input: touch controls and any game controller combined and sent to the core 120 times a second.

#if os(iOS) && canImport(IridiaCtrCore)
import GameController
import IridiaCtrCore
import UIKit

/// The core's button numbers (CtrBridge.h order).
enum CtrKey: Int, CaseIterable {
  case a = 0, b, x, y, up, down, left, right, l, r, start, select
  case zl = 14, zr = 15

  var bit: UInt32 { 1 << UInt32(rawValue) }
}

@MainActor
final class CtrInput: ObservableObject {
  static let shared = CtrInput()

  @Published var controllerConnected = false
  /// Controller shortcut for the quick menu: Menu and Options together.
  var onMenu: (() -> Void)?

  private(set) var touchButtons: UInt32 = 0
  /// Set from the controls screen; read on every poll.
  var map = CtrButtonMap.load()
  var circlePad = CGPoint.zero { didSet { push() } }
  var cStick = CGPoint.zero { didSet { push() } }

  private var timer: Timer?
  private var observer: NSObjectProtocol?
  private var sent: UInt32 = 0
  private var sentPad = CGPoint.zero, sentStick = CGPoint.zero
  private var menuHeld = false
  private var downAt: [UInt32: Date] = [:]
  private static let minHold: TimeInterval = 0.06

  func start() {
    guard timer == nil else { return }
    controllerConnected = false
    observer = NotificationCenter.default.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { _ in
      Task { @MainActor in if GCController.controllers().isEmpty { self.controllerConnected = false } }
    }
    let t = Timer(timeInterval: 1.0 / 120.0, repeats: true) { _ in Task { @MainActor in self.push() } }
    RunLoop.main.add(t, forMode: .common)
    timer = t
  }

  func stop() {
    timer?.invalidate()
    timer = nil
    if let observer { NotificationCenter.default.removeObserver(observer) }
    observer = nil
    downAt = [:]
    touchButtons = 0
    circlePad = .zero
    cStick = .zero
    for k in CtrKey.allCases where sent & k.bit != 0 { CtrBridge.setButton(CtrButton(rawValue: k.rawValue)!, pressed: false) }
    sent = 0
  }

  /// A release comes at least 60 ms after its press, so a quick tap still reaches the game.
  func press(_ key: CtrKey, _ down: Bool) {
    let bit = key.bit
    if down {
      downAt[bit] = Date()
      touchButtons |= bit
      push()
      return
    }
    let held = Date().timeIntervalSince(downAt[bit] ?? .distantPast)
    if held >= Self.minHold {
      touchButtons &= ~bit
      push()
    } else {
      let pressedAt = downAt[bit]
      DispatchQueue.main.asyncAfter(deadline: .now() + (Self.minHold - held)) {
        if self.downAt[bit] == pressedAt { self.touchButtons &= ~bit; self.push() }
      }
    }
  }

  private func push() {
    guard timer != nil else { return }
    var buttons: UInt32 = 0
    var pad = circlePad, stick = cStick
    var menuCombo = false
    for controller in GCController.controllers() {
      guard let g = controller.extendedGamepad else { continue }
      let nintendo = CtrButtonMap.isNintendo(controller)
      for key in CtrButtonMap.keys where map.button(for: key, nintendo: nintendo).isPressed(g) { buttons |= key.bit }
      if g.dpad.up.isPressed { buttons |= CtrKey.up.bit }
      if g.dpad.down.isPressed { buttons |= CtrKey.down.bit }
      if g.dpad.left.isPressed { buttons |= CtrKey.left.bit }
      if g.dpad.right.isPressed { buttons |= CtrKey.right.bit }
      if g.buttonMenu.isPressed && g.buttonOptions?.isPressed == true { menuCombo = true }
      func pick(_ a: CGFloat, _ b: Float) -> CGFloat { abs(a) > abs(CGFloat(b)) ? a : CGFloat(b) }
      pad = CGPoint(x: pick(pad.x, g.leftThumbstick.xAxis.value), y: pick(pad.y, g.leftThumbstick.yAxis.value))
      stick = CGPoint(x: pick(stick.x, g.rightThumbstick.xAxis.value), y: pick(stick.y, g.rightThumbstick.yAxis.value))
    }
    if menuCombo {
      buttons &= ~(CtrKey.start.bit | CtrKey.select.bit)
      if !menuHeld { onMenu?() }
    }
    menuHeld = menuCombo
    let fromController = buttons != 0 || (circlePad == .zero && cStick == .zero && abs(pad.x) + abs(pad.y) + abs(stick.x) + abs(stick.y) > 0.5)
    if fromController && !controllerConnected { controllerConnected = true }
    buttons |= touchButtons
    let changed = buttons ^ sent
    if changed != 0 {
      for k in CtrKey.allCases where changed & k.bit != 0 {
        CtrBridge.setButton(CtrButton(rawValue: k.rawValue)!, pressed: buttons & k.bit != 0)
      }
      sent = buttons
    }
    if pad != sentPad { CtrBridge.setCirclePadX(Float(pad.x), y: Float(pad.y)); sentPad = pad }
    if stick != sentStick { CtrBridge.setCStickX(Float(stick.x), y: Float(stick.y)); sentStick = stick }
  }
}

enum CtrHaptics {
  private static let generator = UIImpactFeedbackGenerator(style: .light)
  static func tap() {
    if IridiaHaptics.enabled { generator.impactOccurred(intensity: 0.6) }
  }
}
#endif
