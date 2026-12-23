// SPDX-License-Identifier: GPL-2.0-or-later
//
// The 3DS game screen: the two screens in the chosen layout, bottom-screen touch, touch controls, the quick menu,
// and the external display (top screen on the TV, bottom screen and controls on the device).

#if os(iOS) && canImport(IridiaCtrCore)
import GCControlsCore
import IridiaCtrCore
import IridiaStore
import Photos
import SwiftUI
import UIKit

/// One 3DS screen: a CAMetalLayer view the core draws into. The two views live for the whole game, so they can
/// move between layouts and onto an external display without the core noticing.
final class CtrScreenView: UIView {
  override class var layerClass: AnyClass { CAMetalLayer.self }
  var metalLayer: CAMetalLayer { layer as! CAMetalLayer }
  let isBottom: Bool
  private(set) var pixelSize = CGSize.zero
  var onResize: ((CGSize) -> Void)?

  init(bottom: Bool) {
    isBottom = bottom
    super.init(frame: CGRect(x: 0, y: 0, width: bottom ? 320 : 400, height: 240))
    backgroundColor = .black
    isMultipleTouchEnabled = false
    isUserInteractionEnabled = bottom
    pixelSize = CGSize(width: frame.width * 3, height: frame.height * 3)
  }

  required init?(coder: NSCoder) { fatalError() }

  #if !APPSTORE
  /// A still picture in place of the core's frames, for screenshots without the core.
  func showStill(_ image: UIImage) {
    let still = UIImageView(image: image)
    still.contentMode = .scaleToFill
    still.layer.magnificationFilter = .nearest
    addSubview(still)
  }
  #endif

  override func layoutSubviews() {
    super.layoutSubviews()
    for still in subviews { still.frame = bounds }
    let scale = window?.screen.nativeScale ?? traitCollection.displayScale
    metalLayer.contentsScale = scale
    let px = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
    guard px.width > 0, px.height > 0, px != pixelSize else { return }
    pixelSize = px
    metalLayer.drawableSize = px
    onResize?(px)
  }

  // The bottom screen's touch: the view has the 3DS screen's shape, so its own coordinates map straight across.
  private func send(_ touches: Set<UITouch>) {
    guard let t = touches.first, let p = CtrScreenLayout.touch(t.location(in: self), in: bounds.size) else { return }
    CtrBridge.touchAt(x: Float(p.x), y: Float(p.y))
  }
  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { send(touches) }
  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { send(touches) }
  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { CtrBridge.touchEnded() }
  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { CtrBridge.touchEnded() }
}

@MainActor
final class CtrScreens: ObservableObject {
  static let shared = CtrScreens()
  let top = CtrScreenView(bottom: false)
  let bottom = CtrScreenView(bottom: true)
  @Published var running = false

  private init() {
    top.onResize = { px in if CtrBridge.isRunning() { CtrBridge.resizeTopWidth(Int32(px.width), height: Int32(px.height)) } }
    bottom.onResize = { px in if CtrBridge.isRunning() { CtrBridge.resizeBottomWidth(Int32(px.width), height: Int32(px.height)) } }
  }

  func launch(_ game: CtrGame) -> String? {
    let t = top.pixelSize, b = bottom.pixelSize
    let error = CtrBridge.launch(game.id, top: top.metalLayer, topWidth: Int32(t.width), topHeight: Int32(t.height),
                                 bottom: bottom.metalLayer, bottomWidth: Int32(b.width), bottomHeight: Int32(b.height))
    running = error == nil
    return error.map(CtrModel.describe)
  }

  func stop() {
    CtrBridge.stop()
    running = false
  }
}

/// Puts one of the persistent screen views here. The view moves to the newest slot that shows it.
struct CtrScreenSlot: UIViewRepresentable {
  let bottom: Bool

  func makeUIView(context: Context) -> UIView {
    let container = UIView()
    container.backgroundColor = .black
    container.clipsToBounds = true
    adopt(container)
    return container
  }

  func updateUIView(_ container: UIView, context: Context) { adopt(container) }

  private func adopt(_ container: UIView) {
    let screen = bottom ? CtrScreens.shared.bottom : CtrScreens.shared.top
    if screen.superview !== container {
      screen.removeFromSuperview()
      screen.translatesAutoresizingMaskIntoConstraints = true
      screen.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      screen.frame = container.bounds
      container.addSubview(screen)
    }
  }
}

struct CtrPrefs: Codable, Equatable {
  var mode: CtrLayoutMode = .sideBySide
  var swap = false

  private static let key = "ctrLayout"
  private static func key(_ game: CtrGame?) -> String { game.map { "\(key).\(CtrArtwork.key($0))" } ?? key }

  /// A game's own settings if it has them, else the ones every 3DS game shares.
  static func load(for game: CtrGame? = nil) -> CtrPrefs {
    for k in [key(game), key] {
      if let d = UserDefaults.standard.data(forKey: k), let p = try? JSONDecoder().decode(CtrPrefs.self, from: d) { return p }
    }
    return CtrPrefs()
  }
  static func hasOwn(_ game: CtrGame) -> Bool { UserDefaults.standard.data(forKey: key(game)) != nil }
  static func removeOwn(_ game: CtrGame) { UserDefaults.standard.removeObject(forKey: key(game)) }

  /// Saved for the game when it has its own settings (or `own` asks for them), else for every game.
  func save(for game: CtrGame? = nil, own: Bool = false) {
    let k = game.map { own || Self.hasOwn($0) ? Self.key($0) : Self.key } ?? Self.key
    if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: k) }
  }
}

struct CtrPlayView: View {
  let game: CtrGame
  @ObservedObject private var model = CtrModel.shared
  @ObservedObject private var input = CtrInput.shared
  @ObservedObject private var external = ExternalScreen.shared
  @State private var prefs: CtrPrefs
  @State private var bottomShown = false
  @State private var menuOpen = false
  @State private var fastForward = false
  @State private var error: String?
  @State private var launched = false
  @State private var toast: String?
  @State private var fps: Float = 0
  @State private var firstFrame = false
  @State private var editingLayout = false
  @AppStorage(ctrTouchOpacityKey) private var touchOpacity = 1.0
  @AppStorage(PadBackdrop.Console.threeDS.key) private var backdropRaw = PadBackdrop.Console.threeDS.defaultChoice.rawValue
  @State private var layoutEdits: [String: CtrLayoutEdits] = [:]
  @StateObject private var freePlay = CtrFreePlaySession()
  @Environment(\.horizontalSizeClass) private var hSize
  private let perfTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

  init(game: CtrGame) {
    self.game = game
    _prefs = State(initialValue: CtrPrefs.load(for: game))
  }

  var body: some View {
    GeometryReader { geo in
      let insets = geo.safeAreaInsets
      let safe = CtrScreenLayout.Safe(top: insets.top, left: insets.leading, bottom: insets.bottom, right: insets.trailing)
      // The screen draws under the safe area, so the layout works in full-screen coordinates.
      let size = CGSize(width: geo.size.width + insets.leading + insets.trailing,
                        height: geo.size.height + insets.top + insets.bottom)
      let base = CtrScreenLayout.compute(size: size, safe: safe, mode: prefs.mode, swap: prefs.swap,
                                         bottomShown: bottomShown, external: external.connected,
                                         isPad: UIDevice.current.userInterfaceIdiom == .pad, division: hinge(geo))
      let portrait = size.width < size.height
      let layout = base.applying(edits(portrait), size: size, safe: safe)
      ZStack(alignment: .topLeading) {
        Color.black
        if let r = layout.top {
          CtrScreenSlot(bottom: false).frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
        }
        if let r = layout.bottom {
          CtrScreenSlot(bottom: true).frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
        }
        if portrait && !input.controllerConnected {
          let shellTop = max(layout.top?.maxY ?? 0, layout.bottom?.maxY ?? 0) + 4
          PadShellBackground(style: PadBackdrop.choice(raw: backdropRaw, for: .threeDS).style,
                             rect: CGRect(x: 0, y: shellTop, width: size.width, height: max(0, size.height - shellTop)),
                             controls: layout.controls.map { (c, r) in (c.wellShape, r) })
        }
        CtrTouchControls(layout: layout, input: input, onMenu: { openMenu() }, onLayout: nextLayout,
                         onShowBottom: { bottomShown.toggle() })
          .opacity(touchOpacity)
        if editingLayout {
          CtrLayoutEditor(base: base, size: size, safe: safe, edits: editsBinding(portrait)) {
            editingLayout = false
            CtrBridge.setPaused(false)
          }
        }
        if showLoadingCard {
          let r = layout.top ?? layout.bottom ?? CGRect(origin: .zero, size: size)
          GameLoadingCard(title: game.name, artwork: CtrArtwork.image(game), symbol: "rectangle.split.1x2",
                          status: CL("Loading"), accent: CtrTheme.accent)
            .scaleEffect(min(1, max(0.72, r.height / 270)))
            .position(x: r.midX, y: r.midY)
            .transition(.opacity)
        }
        if let left = freePlay.left {
          Label(UnlockText.clock(left), systemImage: "hourglass")
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 10).frame(height: 26)
            .background(Capsule().fill(.black.opacity(0.55)))
            .offset(x: safe.left + 12, y: safe.top + 8)
            .allowsHitTesting(false)
        }
        if let toast = toast ?? freePlay.toast {
          Text(toast)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(.black.opacity(0.7)))
            .frame(maxWidth: .infinity)
            .offset(y: safe.top + 12)
        }
        #if !APPSTORE
        if UserDefaults.standard.bool(forKey: "ctrShowFps") {
          Text(String(format: "%.1f fps", fps))
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .foregroundStyle(.green)
            .offset(x: safe.left + 8, y: safe.top + 38)
        }
        #endif
      }
      .ignoresSafeArea()
    }
    .statusBarHidden()
    .persistentSystemOverlays(.hidden)
    .background(Color.black)
    .onAppear(perform: start)
    .onDisappear(perform: finish)
    .onReceive(perfTimer) { _ in
      let p = CtrBridge.perf()
      fps = p.fps
      if !firstFrame && p.fps > 0 {
        withAnimation(.easeOut(duration: 0.3)) { firstFrame = true }
        freePlay.begin()
      }
      freePlay.playing = firstFrame && !menuOpen && !editingLayout && !freePlay.showUnlock
      #if !APPSTORE
      if UserDefaults.standard.bool(forKey: "ctrLogPerf") {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        _ = withUnsafeMutablePointer(to: &info) {
          $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        var use = rusage()
        getrusage(RUSAGE_SELF, &use)
        let cpu = Double(use.ru_utime.tv_sec + use.ru_stime.tv_sec) * 1000 + Double(use.ru_utime.tv_usec + use.ru_stime.tv_usec) / 1000
        NSLog("[3DS] perf fps=%.2f speed=%.3f frames=%llu footprint=%llu peak=%llu thermal=%d cpums=%.0f", p.fps, p.speed, p.frames,
              info.phys_footprint >> 20, info.ledger_phys_footprint_peak >> 20, ProcessInfo.processInfo.thermalState.rawValue, cpu)
      }
      #endif
    }
    .onChange(of: prefs) { _, p in p.save(for: game) }
    .sheet(isPresented: $menuOpen, onDismiss: { if !editingLayout { CtrBridge.setPaused(false) } }) {
      CtrQuickMenu(prefs: $prefs, fastForward: $fastForward, onSave: saveState, onLoad: loadState,
                   onScreenshot: screenshot, onEditLayout: editLayout, onQuit: quit)
        .presentationDetents([.medium, .large])
        .claimsController()
    }
    .iridiaAlert(item: $error, look: .ctr, title: { _ in CL("Can't Open This Game") }, message: { $0 },
                 buttons: { _ in [.ok { quit() }] })
    .onChange(of: fastForward) { _, on in CtrBridge.setFastForward(on) }
    .fullScreenCover(isPresented: $freePlay.showUnlock) {
      CtrUnlockView(context: .timeUp(backIn: freePlay.backIn),
                    onUnlocked: { freePlay.unlocked(); CtrBridge.setPaused(false) },
                    onDismiss: { freePlay.showUnlock = false; quit() })
        .interactiveDismissDisabled(true)
        .claimsController()
    }
  }

  private func start() {
    guard !launched else { return }
    launched = true
    input.onMenu = { openMenu() }
    input.start()
    external.ctrPlaying = true
    // Give the screen views a frame to land in their slots before the core takes their layers.
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
      #if !APPSTORE
      // -ctrNoCore YES: layout screenshots without the core (the Simulator has no Vulkan); the screens are tinted.
      if UserDefaults.standard.bool(forKey: "ctrNoCore") {
        CtrScreens.shared.top.backgroundColor = UIColor(red: 0.20, green: 0.32, blue: 0.55, alpha: 1)
        CtrScreens.shared.bottom.backgroundColor = UIColor(red: 0.80, green: 0.78, blue: 0.72, alpha: 1)
        // -ctrStillTop / -ctrStillBottom <png path>: frames saved by the headless runner, for store screenshots.
        if let top = UserDefaults.standard.string(forKey: "ctrStillTop").flatMap(UIImage.init(contentsOfFile:)) {
          CtrScreens.shared.top.showStill(top)
        }
        if let bottom = UserDefaults.standard.string(forKey: "ctrStillBottom").flatMap(UIImage.init(contentsOfFile:)) {
          CtrScreens.shared.bottom.showStill(bottom)
        }
        autoActions()
        return
      }
      #endif
      if let message = CtrScreens.shared.launch(game) { error = message }
      #if !APPSTORE
      autoActions()
      #endif
    }
  }

  private func finish() {
    freePlay.end()
    input.stop()
    input.onMenu = nil
    external.ctrPlaying = false
    CtrScreens.shared.stop()
  }

  private var showLoadingCard: Bool {
    #if !APPSTORE
    // Layout screenshots without the core never get a frame; -ctrShowLoading YES keeps the card for its own shot.
    let d = UserDefaults.standard
    if d.bool(forKey: "ctrNoCore") && !d.bool(forKey: "ctrShowLoading") { return false }
    #endif
    return !firstFrame && error == nil && !menuOpen && !editingLayout
  }

  /// The hinge of a foldable while it divides the screen, in the layout's coordinates.
  private func hinge(_ proxy: GeometryProxy) -> CGRect? {
    guard #available(iOS 27.1, *),
          let region = proxy.reservedRegions(kind: .division).first(where: \.isActive) else { return nil }
    return region.frame.offsetBy(dx: proxy.safeAreaInsets.leading, dy: proxy.safeAreaInsets.top)
  }

  private func edits(_ portrait: Bool) -> CtrLayoutEdits {
    layoutEdits[CtrLayoutEdits.storageKey(portrait: portrait, mode: prefs.mode)]
      ?? CtrLayoutEdits.load(portrait: portrait, mode: prefs.mode)
  }

  private func editsBinding(_ portrait: Bool) -> Binding<CtrLayoutEdits> {
    Binding(get: { edits(portrait) }, set: { e in
      layoutEdits[CtrLayoutEdits.storageKey(portrait: portrait, mode: prefs.mode)] = e
      e.save(portrait: portrait, mode: prefs.mode)
    })
  }

  private func editLayout() {
    menuOpen = false
    CtrBridge.setPaused(true)
    editingLayout = true
  }

  private func openMenu() {
    guard !menuOpen, !editingLayout else { return }
    CtrBridge.setPaused(true)
    menuOpen = true
  }

  private func nextLayout() {
    let all = CtrLayoutMode.allCases
    prefs.mode = all[(all.firstIndex(of: prefs.mode)! + 1) % all.count]
    bottomShown = false
  }

  private func saveState(_ slot: Int) {
    CtrBridge.saveStateSlot(Int32(slot))
    show(String(format: CL("Saved to slot %d"), slot))
  }

  private func loadState(_ slot: Int) {
    guard CtrBridge.stateFile(forSlot: Int32(slot)) != nil else { show(CL("That slot is empty")); return }
    CtrBridge.loadStateSlot(Int32(slot))
    show(String(format: CL("Loaded slot %d"), slot))
  }

  private func screenshot() {
    CtrBridge.screenshot { png in
      guard let png else { show(CL("Couldn't take a screenshot")); return }
      let dir = CtrModel.shared.gamesDir.appendingPathComponent("Screenshots", isDirectory: true)
      try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
      let f = DateFormatter()
      f.dateFormat = "yyyy-MM-dd HH.mm.ss"
      try? png.write(to: dir.appendingPathComponent("\(game.name) \(f.string(from: Date())).png"))
      show(CL("Screenshot saved in the 3DS folder"))
    }
  }

  private func show(_ text: String) {
    withAnimation { toast = text }
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { withAnimation { if toast == text { toast = nil } } }
  }

  private func quit() {
    menuOpen = false
    model.quit()
  }

  #if !APPSTORE
  private func turn(_ o: String) {
    guard let scene = UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene else { return }
    let device: UIInterfaceOrientation = o == "landscape" ? .landscapeRight : .portrait
    scene.requestGeometryUpdate(.iOS(interfaceOrientations: o == "landscape" ? .landscapeRight : .portrait)) { error in
      NSLog("[3DS] test hook: orientation request failed: %@", error.localizedDescription)
      Task { @MainActor in UIDevice.current.setValue(device.rawValue, forKey: "orientation") }
    }
  }

  /// Test hooks: -ctrLayout sideBySide|largeTop|topOnly, -ctrSwap YES, -ctrBottomShown YES, -ctrShot <seconds> saves
  /// a screenshot, -ctrOrientation landscape|portrait turns the screen without rotating the device.
  private func tap(_ key: CtrKey) {
    input.press(key, true)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { input.press(key, false) }
  }

  private func autoActions() {
    let d = UserDefaults.standard
    if let o = d.string(forKey: "ctrOrientation") {
      DispatchQueue.main.asyncAfter(deadline: .now() + 2) { turn(o) }
    }
    if let m = d.string(forKey: "ctrLayout").flatMap(CtrLayoutMode.init(rawValue:)) { prefs.mode = m }
    if d.object(forKey: "ctrSwap") != nil { prefs.swap = d.bool(forKey: "ctrSwap") }
    if d.bool(forKey: "ctrBottomShown") { bottomShown = true }
    let menuAfter = d.double(forKey: "ctrMenuAfter")
    if menuAfter > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + menuAfter) { openMenu() } }
    // -ctrAutoInput YES: presses A every 3 s for 45 s (through the title and file screens), then walks forward
    // jumping now and then, so a measured run is gameplay rather than a still title screen.
    if d.bool(forKey: "ctrAutoInput") {
      for i in 0..<15 {
        DispatchQueue.main.asyncAfter(deadline: .now() + 20 + Double(i) * 3) { tap(.a) }
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 66) { input.circlePad = CGPoint(x: 0.15, y: 1) }
      for i in 0..<60 {
        DispatchQueue.main.asyncAfter(deadline: .now() + 68 + Double(i) * 2) { tap(.b) }
      }
    }
    let editAfter = d.double(forKey: "ctrEditLayoutAfter")
    if editAfter > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + editAfter) { editLayout() } }
    let after = d.double(forKey: "ctrShot")
    if after > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + after) { screenshot() } }
  }
  #endif
}

struct CtrQuickMenu: View {
  @Binding var prefs: CtrPrefs
  @Binding var fastForward: Bool
  let onSave: (Int) -> Void
  let onLoad: (Int) -> Void
  let onScreenshot: () -> Void
  let onEditLayout: () -> Void
  let onQuit: () -> Void
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      List {
        Section {
          Button { dismiss() } label: { Label(CL("Resume"), systemImage: "play.fill") }
          Toggle(isOn: $fastForward) { Label(CL("Fast Forward"), systemImage: "forward.fill") }
        }
        Section(CL("Save States")) {
          ForEach(1...3, id: \.self) { slot in
            HStack {
              Text(String(format: CL("Slot %d"), slot))
              Spacer()
              Button(CL("Save")) { onSave(slot); dismiss() }.buttonStyle(.bordered)
              Button(CL("Load")) { onLoad(slot); dismiss() }.buttonStyle(.bordered)
                .disabled(CtrBridge.stateFile(forSlot: Int32(slot)) == nil)
            }
          }
        }
        Section(CL("Screens")) {
          Picker(selection: $prefs.mode) {
            Text(CL("Side by side")).tag(CtrLayoutMode.sideBySide)
            Text(CL("Large top screen")).tag(CtrLayoutMode.largeTop)
            Text(CL("Top screen only")).tag(CtrLayoutMode.topOnly)
          } label: { Label(CL("Landscape layout"), systemImage: "rectangle.split.2x1") }
          Toggle(isOn: $prefs.swap) { Label(CL("Swap screens"), systemImage: "arrow.up.arrow.down") }
          Button { onEditLayout() } label: { Label(L("Edit Layout"), systemImage: "hand.draw") }
          NavigationLink { CtrControllersView(pushed: true) } label: {
            Label(L("Game Controllers"), systemImage: "gamecontroller")
          }
        }
        Section {
          Button { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onScreenshot() } } label: {
            Label(CL("Take Screenshot"), systemImage: "camera")
          }
          Button(role: .destructive) { onQuit() } label: { Label(CL("Quit Game"), systemImage: "xmark.circle") }
        }
      }
      .navigationTitle(CL("Menu"))
      .navigationBarTitleDisplayMode(.inline)
      .ctrScreen()
    }
  }
}

/// Settings kept for one game: its screen layout, apart from the other 3DS games.
struct CtrGameSettingsView: View {
  let game: CtrGame
  @State private var prefs: CtrPrefs
  @Environment(\.dismiss) private var dismiss

  init(game: CtrGame) {
    self.game = game
    _prefs = State(initialValue: CtrPrefs.load(for: game))
  }

  var body: some View {
    NavigationStack {
      List {
        Section {
          Picker(selection: $prefs.mode) {
            Text(CL("Side by side")).tag(CtrLayoutMode.sideBySide)
            Text(CL("Large top screen")).tag(CtrLayoutMode.largeTop)
            Text(CL("Top screen only")).tag(CtrLayoutMode.topOnly)
          } label: { Label(CL("Landscape layout"), systemImage: "rectangle.split.2x1") }
          Toggle(isOn: $prefs.swap) { Label(CL("Swap screens"), systemImage: "arrow.up.arrow.down") }
        } header: {
          Text(CL("Screens"))
        } footer: {
          Text(CL("These settings are only for this game."))
        }
        if CtrPrefs.hasOwn(game) {
          Section {
            Button(L("Reset")) {
              CtrPrefs.removeOwn(game)
              prefs = CtrPrefs.load(for: game)
            }
          }
        }
      }
      .navigationTitle(game.name)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("Done")) { dismiss() } } }
      .foregroundStyle(CtrTheme.ink)
      .ctrScreen()
      .onChange(of: prefs) { _, p in p.save(for: game, own: true) }
    }
  }
}

/// The external display while a 3DS game runs: the top screen fitted on black.
struct CtrExternalScreenView: View {
  @ObservedObject private var screen = ExternalScreen.shared

  var body: some View {
    if screen.ctrPlaying {
      GeometryReader { g in
        let r = CtrScreenLayout.externalTop(in: g.size)
        ZStack(alignment: .topLeading) {
          Color.black
          CtrScreenSlot(bottom: false)
            .frame(width: r.width, height: r.height)
            .offset(x: r.minX, y: r.minY)
        }
      }
      .ignoresSafeArea()
    } else {
      Color.clear.allowsHitTesting(false)
    }
  }
}
#endif
