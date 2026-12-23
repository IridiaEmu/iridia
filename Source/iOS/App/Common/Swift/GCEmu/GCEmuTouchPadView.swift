// SPDX-License-Identifier: GPL-2.0-or-later
//
// gc-emu: our on-screen GameCube controller (Packages/GCControls) inside the Iridia
// baseline app, replacing Iridia's TCGameCubePad. It feeds Iridia's existing input
// path (TCManagerInterface), sending only the inputs that changed.
//
// Temporary bridge until our own app shell (Phase 5) and the lock-free core read
// of gcpad_read (Phase 4) replace this path.

#if os(iOS)
import GCControlsCore
import GCControlsUI
import UIKit

/// What a plain tap on the on-screen L and R does (chosen in Edit Layout). Not set: L full, R light.
enum GCTouchTriggerTap {
  static let lKey = "gc_touch_l_tap"
  static let rKey = "gc_touch_r_tap"
  static let fullRKey = "gc_touch_r_full_button"

  static var l: TriggerTap {
    get { UserDefaults.standard.string(forKey: lKey).flatMap(TriggerTap.init(rawValue:)) ?? .full }
    set { UserDefaults.standard.set(newValue.rawValue, forKey: lKey) }
  }

  static var r: TriggerTap {
    get { UserDefaults.standard.string(forKey: rKey).flatMap(TriggerTap.init(rawValue:)) ?? .light }
    set { UserDefaults.standard.set(newValue.rawValue, forKey: rKey) }
  }

  /// Whether the extra R FULL button shows. Off unless chosen.
  static var showsFullR: Bool {
    get { UserDefaults.standard.bool(forKey: fullRKey) }
    set { UserDefaults.standard.set(newValue, forKey: fullRKey) }
  }
}

extension Notification.Name {
  /// A GameCube touch layout was edited or reset: a pad in a running game loads it again.
  static let gcEmuLayoutChanged = Notification.Name("GCEmuLayoutChanged")
}

final class GCEmuTouchPadView: UIView {
  /// Where GameCube layouts live, for play and for Edit Layout alike.
  static func layoutStore() -> LayoutOverrideStore {
    LayoutOverrideStore(directory: LayoutOverrideStore.defaultDirectory())
  }

  /// Puts every GameCube layout (portrait and landscape) back to the default.
  static func resetAllLayouts(store: LayoutOverrideStore = layoutStore()) {
    for orientation in [SkinOrientation.portrait, .landscape] {
      store.reset(skin: BuiltinSkins.default.identifier, orientation: orientation)
    }
    NotificationCenter.default.post(name: .gcEmuLayoutChanged, object: nil)
  }

  /// Touchscreen controller port, assigned by the emulation screen.
  var port: Int = 0 {
    didSet {
      guard oldValue != port else { return }
      TCManagerInterface.clearAll(forController: oldValue)
      last = PadState.neutralPacked
      send(current)
    }
  }

  private let pad = TouchControllerView(frame: .zero)
  private let overrideStore: LayoutOverrideStore
  private var layoutObserver: NSObjectProtocol?

  /// Edit Layout: touches move (drag) and resize (pinch) controls instead of playing; each change is saved.
  /// An editing pad sends no input.
  var isEditing = false {
    didSet { pad.isEditing = isEditing }
  }

  var currentOverrides: LayoutOverrides { pad.overrides }
  private var last = PadState.neutralPacked
  private var slideTip: [Int: DispatchWorkItem] = [:]
  private var current = PadState.neutralPacked
  private var loadedOrientation: SkinOrientation?

  // Iridia's GameCube button IDs (TCButtonType).
  private static let buttonIDs: [(GCButtons, Int)] = [
    (.a, TCButtonType.gcButtonA.rawValue), (.b, TCButtonType.gcButtonB.rawValue),
    (.start, TCButtonType.gcButtonStart.rawValue), (.x, TCButtonType.gcButtonX.rawValue),
    (.y, TCButtonType.gcButtonY.rawValue), (.z, TCButtonType.gcButtonZ.rawValue),
    (.dpadUp, TCButtonType.gcButtonUp.rawValue), (.dpadDown, TCButtonType.gcButtonDown.rawValue),
    (.dpadLeft, TCButtonType.gcButtonLeft.rawValue), (.dpadRight, TCButtonType.gcButtonRight.rawValue),
  ]

  override convenience init(frame: CGRect) {
    self.init(frame: frame, store: Self.layoutStore())
  }

  init(frame: CGRect, store: LayoutOverrideStore) {
    overrideStore = store
    super.init(frame: frame)
    backgroundColor = .clear
    isMultipleTouchEnabled = true
    pad.skin = BuiltinSkins.default
    pad.onStateChange = { [weak self] packed in self?.send(packed) }
    pad.onMenu = { NotificationCenter.default.post(name: Notification.Name("DOLShowPauseMenu"), object: nil) }
    pad.onOverridesChanged = { [weak self] in self?.saveLayout($0) }
    pad.settings.hapticsEnabled = IridiaHaptics.enabled
    pad.settings.lTap = GCTouchTriggerTap.l
    pad.settings.rTap = GCTouchTriggerTap.r
    pad.settings.showsFullR = GCTouchTriggerTap.showsFullR
    pad.shellStyle = PadBackdrop.gameCubeShellStyle()
    addSubview(pad)
    observeLayoutChanges()
    // Follow Settings > Controllers > Vibration and the controller background, also when they change mid-game.
    defaultsObserver = NotificationCenter.default.addObserver(
      forName: UserDefaults.didChangeNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self else { return }
        var settings = self.pad.settings
        settings.hapticsEnabled = IridiaHaptics.enabled
        settings.lTap = GCTouchTriggerTap.l
        settings.rTap = GCTouchTriggerTap.r
        settings.showsFullR = GCTouchTriggerTap.showsFullR
        if settings != self.pad.settings { self.pad.settings = settings }
        self.pad.shellStyle = PadBackdrop.gameCubeShellStyle()
      }
    }
  }

  private var defaultsObserver: NSObjectProtocol?

  private func observeLayoutChanges() {
    layoutObserver = NotificationCenter.default.addObserver(forName: .gcEmuLayoutChanged, object: nil, queue: .main) { [weak self] note in
      MainActor.assumeIsolated {
        guard let self, note.object as? GCEmuTouchPadView !== self else { return }
        self.reloadLayout()
      }
    }
  }

  private var orientationNow: SkinOrientation { bounds.width > bounds.height ? .landscape : .portrait }

  func reloadLayout() {
    let o = loadedOrientation ?? orientationNow
    pad.overrides = overrideStore.load(skin: pad.skin.identifier, orientation: o)
  }

  func saveLayout(_ overrides: LayoutOverrides) {
    overrideStore.save(overrides, skin: pad.skin.identifier, orientation: loadedOrientation ?? orientationNow)
    NotificationCenter.default.post(name: .gcEmuLayoutChanged, object: self)
  }

  /// Edit Layout's Reset: both orientations back to the default.
  func resetLayout() {
    for orientation in [SkinOrientation.portrait, .landscape] {
      overrideStore.reset(skin: pad.skin.identifier, orientation: orientation)
    }
    pad.overrides = LayoutOverrides()
    NotificationCenter.default.post(name: .gcEmuLayoutChanged, object: self)
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func layoutSubviews() {
    super.layoutSubviews()
    let o: SkinOrientation = bounds.width > bounds.height ? .landscape : .portrait
    if loadedOrientation != o {  // only on rotation, never per frame
      loadedOrientation = o
      pad.orientation = o
      pad.overrides = overrideStore.load(skin: pad.skin.identifier, orientation: o)
    }
    // Portrait: controller fills the bottom half. Landscape: overlay on the whole screen.
    pad.frame = o == .portrait
      ? CGRect(x: 0, y: bounds.height * 0.5, width: bounds.width, height: bounds.height * 0.5)
      : bounds
    pad.layoutIfNeeded()
    publishCornerClearance()
  }

  private func publishCornerClearance() {
    guard let window else { return }
    let safe = window.safeAreaInsets
    let band = safe.top + TouchOverlayCorner.buttonBottom
    let blockers = pad.controlFrames.map { pad.convert($0, to: window) }
      .filter { $0.minY < band && $0.midX > window.bounds.width / 2 }
    let clearance = blockers.map(\.minX).min().map { window.bounds.width - safe.right - $0 + 8 } ?? 0
    if TouchOverlayCorner.shared.trailingClearance != clearance { TouchOverlayCorner.shared.trailingClearance = clearance }
  }

  /// Only touches that land on our controls are ours; everything else reaches the
  /// game view and Iridia's gestures underneath.
  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    let p = convert(point, to: pad)
    return pad.point(inside: p, with: event) ? pad.hitTest(p, with: event) : nil
  }

  override func willMove(toSuperview newSuperview: UIView?) {
    super.willMove(toSuperview: newSuperview)
    if newSuperview == nil, !isEditing { release() }
  }

  deinit {
    if let defaultsObserver { NotificationCenter.default.removeObserver(defaultsObserver) }
    if let layoutObserver { NotificationCenter.default.removeObserver(layoutObserver) }
    guard !isEditing else { return }
    let p = port
    DispatchQueue.main.async { TCManagerInterface.clearAll(forController: p) }
  }

  private func release() {
    TCManagerInterface.clearAll(forController: port)
    last = PadState.neutralPacked
    current = PadState.neutralPacked
  }

  // MARK: PadState → TCManagerInterface (diffed)

  private func send(_ packed: UInt64) {
    current = packed
    guard packed != last else { return }
    let new = PadState(packed: packed), old = PadState(packed: last)
    last = packed

    if new.buttons != old.buttons {
      for (bit, id) in Self.buttonIDs where new.buttons.contains(bit) != old.buttons.contains(bit) {
        TCManagerInterface.setButtonStateFor(id, controller: port, state: new.buttons.contains(bit))
      }
    }
    if new.stickX != old.stickX || new.stickY != old.stickY {
      sendStick(base: TCButtonType.gcStickMain.rawValue, x: new.stickX, y: new.stickY)
    }
    if new.cStickX != old.cStickX || new.cStickY != old.cStickY {
      sendStick(base: TCButtonType.gcStickC.rawValue, x: new.cStickX, y: new.cStickY)
    }
    sendTrigger(TCButtonType.gcTriggerL.rawValue, new.triggerL, old.triggerL, click: new.buttons.contains(.l), wasClick: old.buttons.contains(.l))
    sendTrigger(TCButtonType.gcTriggerR.rawValue, new.triggerR, old.triggerR, click: new.buttons.contains(.r), wasClick: old.buttons.contains(.r))
  }

  /// Iridia/Android ButtonManager convention: base+1…+4 = up, down, left, right, each
  /// carrying the signed axis value in screen space (+y = down), as TCJoystick sends it.
  private func sendStick(base: Int, x: UInt8, y: UInt8) {
    let fx = Float(Int(x) - 128) / 127
    let fy = -Float(Int(y) - 128) / 127  // PadState +y = up → screen +y = down
    let axes = [min(fy, 0), min(fy, 1), min(fx, 0), min(fx, 1)]
    for (i, v) in axes.enumerated() {
      TCManagerInterface.setAxisValueFor(base + i + 1, controller: port, value: max(-1, min(1, v)))
    }
  }

  private func sendTrigger(_ id: Int, _ v: UInt8, _ old: UInt8, click: Bool, wasClick: Bool) {
    if v != old { TCManagerInterface.setAxisValueFor(id, controller: port, value: Float(v) / 255) }
    if click != wasClick { TCManagerInterface.setButtonStateFor(id, controller: port, state: click) }
    if v > 0 && !click {
      if slideTip[id] == nil && GCTriggerSlideTip.wanted {
        let work = DispatchWorkItem { [weak self] in
          guard let self, self.window != nil else { return }
          self.slideTip[id] = nil
          GCTriggerSlideTip.show(left: id == TCButtonType.gcTriggerL.rawValue)
        }
        slideTip[id] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + GCTriggerSlideTip.holdDelay, execute: work)
      }
    } else if let work = slideTip.removeValue(forKey: id) {
      work.cancel()
    }
  }
}

/// A trigger held at a light press never clicks, and some games need the click (to stand and aim, for example).
/// The first couple of times that happens, say how to press it all the way.
enum GCTriggerSlideTip {
  static let holdDelay: TimeInterval = 1.5
  private static let countKey = "gc_trigger_slide_tip_count"
  private static let maxShows = 2

  static var wanted: Bool { UserDefaults.standard.integer(forKey: countKey) < maxShows }

  static func show(left: Bool) {
    guard wanted else { return }
    UserDefaults.standard.set(UserDefaults.standard.integer(forKey: countKey) + 1, forKey: countKey)
    EmulationToast.post(left ? L("Slide down while holding L to press it all the way") : L("Slide down while holding R to press it all the way"))
  }
}
#endif
