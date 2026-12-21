// SPDX-License-Identifier: GPL-2.0-or-later
//
// gc-emu: the Wii U game screen. The TV and GamePad pictures in the player's layout (WiiULayout.swift), GamePad
// touch, touch controls on top (hidden once a game controller is used), the layout button, the speed readout,
// the pause menu, and the free play session.

#if os(iOS) && canImport(IridiaCafeCore)
import Combine
import GameController
import IridiaCafeCore
import IridiaStore
import SwiftUI
import UIKit

/// UIView backed by a CAMetalLayer; the core presents into it from its GPU thread.
final class WiiUMetalView: UIView {
  override class var layerClass: AnyClass { CAMetalLayer.self }
  var metalLayer: CAMetalLayer { layer as! CAMetalLayer }
  var onLayout: ((CGSize) -> Void)?

  override func layoutSubviews() {
    super.layoutSubviews()
    metalLayer.contentsScale = window?.screen.nativeScale ?? traitCollection.displayScale
    onLayout?(bounds.size)
  }
}

/// The main picture (the TV, or the GamePad in GamePad full screen). Starts the game once the view has its size.
struct WiiUMetalHost: UIViewRepresentable {
  let game: WiiUGame
  /// What the main picture shows when the game starts (it can change while it runs).
  let showsGamePad: Bool
  let onLaunched: () -> Void
  @Binding var error: String?

  func makeUIView(context: Context) -> WiiUMetalView {
    let view = WiiUMetalView()
    view.backgroundColor = .black
    var launched = false
    let gamePad = showsGamePad
    view.onLayout = { size in
      guard size.width > 0, size.height > 0 else { return }
      if !launched {
        launched = true
        DispatchQueue.main.async {
          WiiUSettings.applyToEngine()
          CemuBridge.setGamePadOnMainScreen(gamePad)
          if let message = CemuBridge.launch(game.title, layer: view.metalLayer, width: Int32(size.width), height: Int32(size.height)) {
            if message == CemuBridge.discKeyMissingMessage() {
              WiiUModel.shared.keyFailed(game)
              return
            }
            error = message
          } else {
            onLaunched()
          }
        }
      } else {
        CemuBridge.resizeWidth(Int32(size.width), height: Int32(size.height))
      }
    }
    return view
  }

  func updateUIView(_ uiView: WiiUMetalView, context: Context) {}
}

/// The second picture (the GamePad, or the TV after Swap screens) in its own view, drawn by the core into a
/// second layer. It starts drawing once the game is running and stops when the view goes away (no cost while
/// only one picture is shown).
struct SecondScreenHost: UIViewRepresentable {
  final class Coordinator {
    var attached = false
    var gone = false
  }
  /// The view whose layer the core draws into now (a newer view takes over from an older one).
  @MainActor private static weak var current: WiiUMetalView?

  func makeCoordinator() -> Coordinator { Coordinator() }

  func makeUIView(context: Context) -> WiiUMetalView {
    let view = WiiUMetalView()
    view.backgroundColor = .black
    let c = context.coordinator
    func attach(_ size: CGSize) {
      guard !c.attached, !c.gone, view.window != nil else { return }
      guard CemuBridge.isRunning() else {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { attach(view.bounds.size) }
        return
      }
      c.attached = true
      if Self.current != nil && Self.current !== view { _ = CemuBridge.setGamePadLayer(nil, width: 0, height: 0) }
      Self.current = view
      _ = CemuBridge.setGamePadLayer(view.metalLayer, width: Int32(size.width), height: Int32(size.height))
    }
    view.onLayout = { size in
      guard size.width > 0, size.height > 0 else { return }
      if c.attached {
        CemuBridge.resizeGamePadWidth(Int32(size.width), height: Int32(size.height))
      } else {
        attach(size)
      }
    }
    return view
  }

  func updateUIView(_ uiView: WiiUMetalView, context: Context) {}

  /// A window going away (an external display disconnecting): stop drawing into a layer inside it.
  @MainActor static func release(in window: UIWindow) {
    guard let view = current, view.window === window else { return }
    current = nil
    if CemuBridge.isRunning() { _ = CemuBridge.setGamePadLayer(nil, width: 0, height: 0) }
  }

  static func dismantleUIView(_ view: WiiUMetalView, coordinator: Coordinator) {
    coordinator.gone = true
    guard coordinator.attached, current === view else { return }
    current = nil
    if CemuBridge.isRunning() { _ = CemuBridge.setGamePadLayer(nil, width: 0, height: 0) }
  }
}

struct WiiUPlayView: View {
  let game: WiiUGame
  @ObservedObject private var model = WiiUModel.shared
  @StateObject private var input = PadInput.shared
  @StateObject private var freePlay = WiiUFreePlaySession()
  @StateObject private var screens: WiiUScreenModel
  @ObservedObject private var external = ExternalScreen.shared
  @State private var error: String?
  @State private var showPause = false
  @State private var fps: Float = 0
  @State private var shaderProgress: Float = -1
  @State private var compileTicks = 0
  @State private var loadingUntil: Date?
  /// The game's own start-up (black loading screens, notices) until its first real scene; at most 90 s.
  @State private var startingUp = true
  @State private var appearedAt = Date()
  @State private var windowDrag = CGSize.zero
  @State private var showTip = false
  @State private var testControlsHidden = false
  /// From the app's own notifications: scenePhase reads "background" inside this full-screen cover.
  @State private var appActive = UIApplication.shared.applicationState == .active
  @AppStorage("cafeShowSpeed") private var showSpeed = true
  @AppStorage("cafeTouchOpacity") private var touchOpacity = 0.55
  @AppStorage(PadBackdrop.Console.wiiU.key) private var backdropRaw = PadBackdrop.Console.wiiU.defaultChoice.rawValue
  @AppStorage("cafeShowLayoutButton") private var showLayoutButton = true
  @AppStorage("cafeLayoutTipShown") private var tipShown = false

  private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
  private let loadTick = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()
  private let isPad = UIDevice.current.userInterfaceIdiom == .pad

  init(game: WiiUGame) {
    self.game = game
    _screens = StateObject(wrappedValue: WiiUScreenModel(game: game))
  }

  /// The game is held while the pause menu, the purchase screen or another app is in front.
  private var shouldPause: Bool { showPause || freePlay.showUnlock || !appActive }

  /// Set while an external display is connected: the TV picture goes there.
  private var externalPlan: WiiUExternalPlan? { external.connected ? WiiUExternalPlan(prefs: screens.prefs) : nil }

  /// What the core's second layer shows: the TV after Swap screens on the phone, or the external screen's picture.
  private func secondLayerShowsTV(_ layout: WiiUScreenLayout) -> Bool {
    if let plan = externalPlan { return plan.externalShows == .tv }
    return layout.second != nil && layout.secondShows == .tv
  }

  private func applyPause() {
    if CemuBridge.isRunning() { CemuBridge.setPaused(shouldPause) }
  }

  var body: some View {
    GeometryReader { outer in
      let insets = outer.safeAreaInsets
      let size = CGSize(width: outer.size.width + insets.leading + insets.trailing,
                        height: outer.size.height + insets.top + insets.bottom)
      let portrait = size.height > size.width
      let layout = WiiUScreenLayout.compute(prefs: externalPlan?.phonePrefs ?? screens.prefs, size: size,
                                            safe: (insets.top, insets.leading, insets.bottom, insets.trailing),
                                            isPad: isPad, expanded: screens.expanded, division: hinge(outer, insets))
      ZStack(alignment: .topLeading) {
        Color.black
        pictures(layout, size: size)
        if showControls(layout) {
          if portrait {
            let shellTop = WiiUTouchControls.portraitShellTop(size: size, pictureBottom: layout.picturesBottom)
            PadShellBackground(style: PadBackdrop.choice(raw: backdropRaw, for: .wiiU).style,
                               rect: CGRect(x: 0, y: shellTop, width: size.width, height: max(0, size.height - shellTop)),
                               controls: WiiUTouchControls.portraitWells(size: size, pictureBottom: layout.picturesBottom))
          }
          WiiUTouchControls(input: input, portrait: portrait, pictureBottom: layout.picturesBottom,
                            compact: !portrait && layout.mainShows == .gamePad && screens.prefs.controlsStyle == .edges,
                            menuRowY: layout.topBar.midY,
                            lightBackground: portrait && PadBackdrop.choice(raw: backdropRaw, for: .wiiU) == .white)
            .opacity(touchOpacity)
            .frame(width: size.width, height: size.height)
        }
        windowChrome(layout, size: size, insets: insets)
        topBar(layout, size: size, portrait: portrait)
        if screens.showOptions {
          WiiULayoutMenu(model: screens, isPad: isPad, portrait: portrait, anchor: layoutButtonFrame(layout),
                         size: size, onRecenter: recenter)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .transition(.opacity)
        }
        if showTip && showLayoutButton && !screens.showOptions {
          WiiULayoutTip(anchor: layoutButtonFrame(layout), size: size) {
            tipShown = true
            withAnimation { showTip = false }
          }
          .transition(.opacity)
        }
        banner(size: size)
        toastView(size: size, portrait: portrait)
        loadingPill(size: size, portrait: portrait)
        centerCard(size: size, picture: layout.main)
      }
      .frame(width: size.width, height: size.height)
      .ignoresSafeArea()
      .onChange(of: layout.mainShows) { _, shows in CemuBridge.setGamePadOnMainScreen(shows == .gamePad) }
      .onChange(of: secondLayerShowsTV(layout)) { _, tv in CemuBridge.setGamePadLayerShowsTV(tv) }
      .onChange(of: portrait, initial: true) { _, _ in updateMotionOrientation() }
      .onAppear {
        CemuBridge.setGamePadLayerShowsTV(secondLayerShowsTV(layout))
        initialMainShowsGamePad = layout.mainShows == .gamePad
      }
    }
    .statusBarHidden()
    .persistentSystemOverlays(.hidden)
    .claimsController()
    .onAppear {
      UIApplication.shared.isIdleTimerDisabled = true
      appearedAt = Date()
      external.wiiUPlaying = true
      external.wiiUPictureReady = false
      input.start()
      input.onShortcut = { [weak screens] shortcut in
        guard let screens else { return }
        switch shortcut {
        case .nextLayout: screens.cycle(isPad: isPad, portrait: WiiUScreenModel.portrait)
        case .swap: screens.toggleSwap()
        }
      }
      applyMotion()
      if !tipShown { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { withAnimation { showTip = true } } }
    }
    .onDisappear {
      UIApplication.shared.isIdleTimerDisabled = false
      external.wiiUPlaying = false
      external.wiiUPictureReady = false
      input.onShortcut = nil
      input.stop()
      WiiUMotion.shared.stop()
      freePlay.end()
      ReviewPrompt.gameEnded()
    }
    .onChange(of: screens.prefs.motion) { _, _ in applyMotion() }
    .onChange(of: showPause) { _, _ in applyPause() }
    .onChange(of: freePlay.showUnlock) { _, _ in applyPause() }
    .onChange(of: appActive) { _, _ in applyPause() }
    .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in appActive = true }
    .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in appActive = false }
    .onReceive(loadTick) { _ in updateLoading() }
    .onReceive(tick) { _ in
      fps = CemuBridge.perf().fps
      shaderProgress = CemuBridge.shaderLoadProgress()
      if !external.wiiUPictureReady && fps > 0 && !CemuBridge.isLoadingAtBoot() { external.wiiUPictureReady = true }
      if startingUp && ((fps > 0 && CemuBridge.perf().drawsPerFrame >= 50) || Date().timeIntervalSince(appearedAt) > 90) {
        withAnimation(.easeIn(duration: 0.3)) { startingUp = false }
      }
      // The game ended by itself (its own exit): back to the library.
      if CemuBridge.hasGameEnded() { quit(); return }
      testHooks()
      if let coreError = CemuBridge.lastCoreError(), error == nil { error = coreError }
    }
    .sheet(isPresented: $showPause) {
      WiiUPauseSheet(game: game, screens: screens, onResume: { showPause = false },
                     onRecenter: recenter, onQuit: { showPause = false; quit() })
        .presentationDetents([.medium, .large])
        .claimsController()
    }
    .fullScreenCover(isPresented: $freePlay.showUnlock) {
      WiiUUnlockView(context: .timeUp(backIn: freePlay.backIn),
                     onUnlocked: { freePlay.unlocked() },
                     onDismiss: { freePlay.showUnlock = false; quit() })
        .interactiveDismissDisabled(true)
        .claimsController()
    }
  }

  /// Set once, before the game starts: what the main picture shows at launch.
  @State private var initialMainShowsGamePad: Bool?

  // MARK: Pictures

  @ViewBuilder private func pictures(_ layout: WiiUScreenLayout, size: CGSize) -> some View {
    // TV only on an external display: the phone shows no picture, so the main view shrinks to a point
    let hidden = externalPlan?.phoneShowsPicture == false
    let main = hidden ? CGRect(x: 0, y: 0, width: 1, height: 1) : layout.main
    // the main view is never rebuilt (the game draws into it); only its frame changes
    WiiUMetalHost(game: game, showsGamePad: initialMainShowsGamePad ?? (layout.mainShows == .gamePad),
                  onLaunched: { freePlay.begin(); ReviewPrompt.gameStarted() }, error: $error)
      .overlay { if !external.wiiUPictureReady { Color.black.allowsHitTesting(false) } }
      .overlay { if layout.mainShows == .gamePad && !hidden { GamePadTouchArea() } }
      .frame(width: main.width, height: main.height)
      .position(x: main.midX, y: main.midY)
      .accessibilityElement(children: .contain)
      .accessibilityLabel(layout.mainShows == .tv ? L("TV picture") : L("GamePad picture"))
    if let second = layout.second {
      let small = layout.secondIsWindow && !screens.expanded
      let moving = layout.secondIsWindow ? windowDrag : .zero
      SecondScreenHost()
        .overlay { if !external.wiiUPictureReady { Color.black.allowsHitTesting(false) } }
        .overlay {
          if layout.secondShows == .gamePad {
            GamePadTouchArea(onBegin: {
              // a small window: the first tap only enlarges it, so a touch never lands where it can't be seen well
              if small && second.width < size.width * 0.4 { screens.expand(); return false }
              return true
            }, onActivity: { screens.touched() })
          }
        }
        .frame(width: second.width, height: second.height)
        .clipShape(RoundedRectangle(cornerRadius: layout.secondIsWindow ? 8 : 0, style: .continuous))
        .overlay {
          if layout.secondIsWindow {
            RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.white.opacity(0.35), lineWidth: 1)
              .allowsHitTesting(false)
          }
        }
        .shadow(color: .black.opacity(layout.secondIsWindow ? 0.4 : 0), radius: 8)
        .position(x: second.midX, y: second.midY)
        .offset(moving)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(layout.secondShows == .tv ? L("TV picture") : L("GamePad picture"))
    }
  }

  /// The small window's handle (or, when hidden, the button that brings it back), and the shrink button of an
  /// enlarged GamePad window.
  @ViewBuilder private func windowChrome(_ layout: WiiUScreenLayout, size: CGSize, insets: EdgeInsets) -> some View {
    if externalPlan != nil {
      EmptyView()
    } else if let second = layout.second, layout.secondIsWindow {
      if screens.expanded {
        Button { screens.collapse() } label: {
          Image(systemName: "arrow.down.right.and.arrow.up.left")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(WiiUTheme.ink)
            .frame(width: 44, height: 44)
            .background(Circle().fill(.ultraThinMaterial).opacity(0.85))
        }
        .accessibilityLabel(L("Make the window small again"))
        .position(x: min(second.maxX + 26, size.width - 26), y: max(second.minY + 22, 22))
      } else {
        let top = [.topLeft, .topCenter, .topRight].contains(screens.prefs.anchor)
        WiiUWindowHandle(model: screens, window: second, size: size, below: top, dragOffset: $windowDrag)
      }
    } else if screens.prefs.windowHidden, layout.shown == .pip || (layout.shown == .gamePad && screens.prefs.tvWindowInGamePad) {
      let restored = WiiUScreenLayout.compute(prefs: { var p = screens.prefs; p.windowHidden = false; return p }(),
                                              size: size, safe: (insets.top, insets.leading, insets.bottom, insets.trailing), isPad: isPad)
      if let w = restored.second {
        WiiUWindowShowButton(model: screens, at: CGPoint(x: w.midX, y: w.midY),
                             screen: restored.secondShows)
      }
    }
  }

  private func showControls(_ layout: WiiUScreenLayout) -> Bool {
    if input.controllerConnected || testControlsHidden { return false }
    if layout.mainShows == .gamePad && screens.prefs.controlsStyle == .hidden { return false }
    return true
  }

  /// The hinge of a foldable while it divides the screen, in the full-screen coordinates the layout uses.
  private func hinge(_ proxy: GeometryProxy, _ insets: EdgeInsets) -> CGRect? {
    guard #available(iOS 27.1, *),
          let region = proxy.reservedRegions(kind: .division).first(where: \.isActive) else { return nil }
    return region.frame.offsetBy(dx: insets.leading, dy: insets.top)
  }

  @ViewBuilder private func toastView(size: CGSize, portrait: Bool) -> some View {
    if let toast = freePlay.toast {
      Text(toast)
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(WiiUTheme.ink)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .wiiUSurface(radius: 18)
        .padding(.horizontal, 24)
        .frame(width: size.width)
        .position(x: size.width / 2, y: size.height - (portrait ? 60 : 90))
        .transition(.opacity)
        .allowsHitTesting(false)
    }
  }

  @ViewBuilder private func centerCard(size: CGSize, picture: CGRect) -> some View {
    if let error {
      errorCard(error).position(x: size.width / 2, y: size.height / 2)
    } else if !external.wiiUPictureReady && !showPause {
      let preparing = shaderProgress >= 0
      GameLoadingCard(title: game.name, artwork: WiiUArtwork.image(game.title), symbol: "tv",
                      status: preparing ? L("Preparing shaders") : L("Loading"),
                      progress: preparing ? Double(shaderProgress) : nil,
                      note: preparing ? L("This happens once per game after an install or update.") : nil,
                      accent: WiiUTheme.accent)
        .scaleEffect(min(1, max(0.72, picture.height / 260)))
        .position(x: picture.width > 0 ? picture.midX : size.width / 2, y: picture.height > 0 ? picture.midY : size.height / 2)
        .transition(.opacity)
    } else if shaderProgress >= 0 {
      shaderCard.position(x: size.width / 2, y: size.height / 2)
    }
  }

  /// Shown while shaders compile during play (a short stutter is likely), so a slowdown has a reason on screen.
  /// It needs half a second of compiling to appear and stays a second after, so single compiles don't blink it.
  private func updateLoading() {
    let compiling = CemuBridge.pendingShaderCompiles() > 0 || (CemuBridge.isLoadingAtBoot() && shaderProgress < 0)
    compileTicks = compiling ? compileTicks + 1 : 0
    if compileTicks >= 2 {
      if loadingUntil == nil { withAnimation(.easeOut(duration: 0.2)) { loadingUntil = Date().addingTimeInterval(1) } }
      else { loadingUntil = Date().addingTimeInterval(1) }
    } else if let until = loadingUntil, Date() > until {
      withAnimation(.easeIn(duration: 0.3)) { loadingUntil = nil }
    }
  }

  @ViewBuilder private func loadingPill(size: CGSize, portrait: Bool) -> some View {
    let shaders = loadingUntil != nil
    if (shaders || (startingUp && fps > 0)) && shaderProgress < 0 && error == nil && !showPause && external.wiiUPictureReady {
      HStack(spacing: 8) {
        WiiULoadingDots()
        Text(shaders ? L("Loading shaders") : L("Loading"))
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(WiiUTheme.ink)
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 8)
      .wiiUSurface(radius: 16)
      .position(x: size.width / 2, y: portrait ? 70 : 34)
      .transition(.opacity)
      .allowsHitTesting(false)
      .accessibilityHidden(true)
    }
  }

  /// After an install or update the system compiles every shader again; the game waits for that.
  private var shaderCard: some View {
    VStack(spacing: 10) {
      Text(L("Preparing shaders"))
        .font(.system(size: 15, weight: .semibold))
      WiiUProgressBar(value: CGFloat(shaderProgress))
      Text(L("This happens once per game after an install or update."))
        .font(.system(size: 12))
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
    .foregroundStyle(WiiUTheme.ink)
    .padding(16)
    .frame(width: 280)
    .wiiUSurface(radius: 18)
    .allowsHitTesting(false)
  }

  // MARK: Top bar

  private func layoutButtonFrame(_ layout: WiiUScreenLayout) -> CGRect {
    CGRect(x: layout.topBar.minX + 16, y: layout.topBar.minY + 4, width: 44, height: 44)
  }

  private func topBar(_ layout: WiiUScreenLayout, size: CGSize, portrait: Bool) -> some View {
    HStack(spacing: 10) {
      if showLayoutButton {
        WiiULayoutButton(model: screens, shown: layout.shown, isPad: isPad, portrait: portrait)
      }
      // Free play always shows the speed, like GameCube.
      if showSpeed || freePlay.isActive {
        Text(fps > 0 ? String(format: L("%.0f fps"), fps) : L("Loading"))
          .font(.system(size: 13, weight: .semibold, design: .rounded))
          .monospacedDigit()
          .foregroundStyle(WiiUTheme.ink)
          .padding(.horizontal, 10)
          .frame(height: 28)
          .wiiUSurface(radius: 14)
      }
      if let left = freePlay.left {
        Label(UnlockText.clock(left), systemImage: "hourglass")
          .font(.system(size: 13, weight: .semibold, design: .rounded))
          .monospacedDigit()
          .foregroundStyle(WiiUTheme.ink)
          .padding(.horizontal, 10)
          .frame(height: 28)
          .wiiUSurface(radius: 14)
          .accessibilityLabel(UnlockText.clockLabel(left))
      }
      Spacer()
      Button { showPause = true } label: {
        Image(systemName: "pause.fill")
          .font(.system(size: 15, weight: .bold))
          .foregroundStyle(WiiUTheme.accent)
          .frame(width: 44, height: 44)
          .wiiUSurface(radius: 22)
      }
      .buttonStyle(WiiUPress())
      .accessibilityLabel(L("Pause menu"))
    }
    .padding(.horizontal, 16)
    .frame(width: layout.topBar.width, height: layout.topBar.height)
    .position(x: layout.topBar.midX, y: layout.topBar.midY)
  }

  @ViewBuilder private func banner(size: CGSize) -> some View {
    if let text = screens.banner {
      Text(text)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(WiiUTheme.ink)
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .wiiUSurface(radius: 18)
        .position(x: size.width / 2, y: size.height * 0.42)
        .transition(.opacity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)   // VoiceOver hears it as an announcement
    }
  }

  // MARK: Motion

  private func applyMotion() {
    if screens.prefs.motion && WiiUMotion.shared.isAvailable { WiiUMotion.shared.start() } else { WiiUMotion.shared.stop() }
  }

  private func recenter() {
    WiiUMotion.shared.recenter()
    screens.changed(L("Motion recentered"))
  }

  private func updateMotionOrientation() {
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    WiiUMotion.shared.setOrientation(scene?.effectiveGeometry.interfaceOrientation ?? .landscapeRight)
  }

  // MARK: Test hooks

  @State private var testSeconds = 0

  /// Test hooks (not in App Store builds): -wiiuTestPressA <s> taps A every other second for the first s seconds
  /// of play (to get past title screens), -wiiuLogPerf YES logs speed every 10 s, -wiiuTestQuitAfter <s> quits,
  /// -wiiuTouchTest <s> runs the touch-mapping test after s seconds, -wiiuDrawTest <s> draws a line then,
  /// -wiiuLayoutTour <s> goes through the layouts (and the menu) for screenshots.
  private func testHooks() {
    #if !APPSTORE
    let d = UserDefaults.standard
    guard CemuBridge.isRunning(), !CemuBridge.isPaused() else { return }
    testSeconds += 1
    if testSeconds < d.integer(forKey: "wiiuTestPressA"), testSeconds % 2 == 0 {
      input.press(.a, true)
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { input.press(.a, false) }
    }
    if d.bool(forKey: "wiiuLogPerf"), testSeconds % 10 == 0 {
      let perf = CemuBridge.perf()
      NSLog("[WiiU] play %d s, %.1f fps, %u draws per frame, free play %@", testSeconds, fps, perf.drawsPerFrame,
            freePlay.isActive ? "on" : "off")
    }
    if d.integer(forKey: "wiiuTouchTest") > 0, testSeconds == d.integer(forKey: "wiiuTouchTest") {
      showTip = false
      WiiUScreenTests.touchMapping(screens: screens, hideControls: { testControlsHidden = $0 })
    }
    if d.integer(forKey: "wiiuDrawTest") > 0, testSeconds == d.integer(forKey: "wiiuDrawTest") {
      showTip = false
      WiiUScreenTests.drawLine()
    }
    if d.integer(forKey: "wiiuLayoutTour") > 0, testSeconds == d.integer(forKey: "wiiuLayoutTour") {
      showTip = false
      WiiUScreenTests.tour(screens: screens, showTip: { v in withAnimation { showTip = v } }, showPause: { v in showPause = v })
    }
    if d.integer(forKey: "wiiuTestQuitAfter") > 0, testSeconds == d.integer(forKey: "wiiuTestQuitAfter") {
      NSLog("[WiiU] test hook: quitting %@", game.name)
      quit()
    }
    #endif
  }

  private func quit() {
    freePlay.end()
    input.stop()
    WiiUMotion.shared.stop()
    model.quit()
  }

  private func errorCard(_ message: String) -> some View {
    VStack(spacing: 14) {
      Text(L("The game couldn't start")).font(.system(size: 20, weight: .semibold)).foregroundStyle(WiiUTheme.ink)
      Text(message).font(.system(size: 15)).foregroundStyle(WiiUTheme.soft).multilineTextAlignment(.center)
      Button(L("Back to Library")) { quit() }
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(WiiUTheme.onAccent)
        .padding(.horizontal, 24).frame(height: 46)
        .wiiUSurface(radius: 23, prominent: true)
    }
    .padding(26)
    .frame(maxWidth: 420)
    .wiiUSurface(radius: 24)
  }
}

struct WiiUPauseSheet: View {
  let game: WiiUGame
  @ObservedObject var screens: WiiUScreenModel
  let onResume: () -> Void
  let onRecenter: () -> Void
  let onQuit: () -> Void
  @AppStorage("cafeShowSpeed") private var showSpeed = true

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        HStack(spacing: 12) {
          WiiUMark(size: 48).frame(width: 52, height: 52).accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 2) {
            Text(L("Paused")).font(.system(size: 22, weight: .bold)).foregroundStyle(WiiUTheme.ink)
            Text(game.name).font(.system(size: 13)).foregroundStyle(WiiUTheme.soft).lineLimit(1)
          }
        }
        Button(action: onResume) {
          Label(L("Resume"), systemImage: "play.fill")
            .font(.system(size: 19, weight: .bold)).foregroundStyle(WiiUTheme.onAccent)
            .frame(maxWidth: .infinity).frame(minHeight: 60)
            .wiiUSurface(radius: 30, prominent: true)
        }
        .buttonStyle(WiiUPress())
        VStack(alignment: .leading, spacing: 12) {
          Text(L("Screens")).font(.headline)
          WiiUScreenOptions(prefs: $screens.prefs, portrait: WiiUScreenModel.portrait,
                            onPick: { screens.set($0) }, onSwap: { screens.toggleSwap() }, onRecenter: onRecenter)
          Label(WiiUShortcut.text, systemImage: "gamecontroller")
            .font(.footnote).foregroundStyle(WiiUTheme.dim)
        }
        .foregroundStyle(WiiUTheme.ink)
        .padding(16)
        .wiiUSurface(radius: 18)
        Toggle(L("Show speed"), isOn: $showSpeed)
          .foregroundStyle(WiiUTheme.ink)
          .padding(16)
          .wiiUSurface(radius: 18)
        Button(action: onQuit) {
          Text(L("Quit Game"))
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.red)
            .frame(maxWidth: .infinity, minHeight: 50)
            .wiiUSurface(radius: 25)
        }
        .buttonStyle(WiiUPress())
        Text(L("Save in the game before you quit. Quitting keeps everything the game has saved."))
          .font(.caption).foregroundStyle(WiiUTheme.dim)
      }
      .padding(20)
    }
    .background(WiiUTheme.stage)
    .tint(WiiUTheme.accent)
  }
}

/// Wii U free play: counts play against the Wii U's 15 minutes, only while the game runs and isn't paused. When they
/// run out the game is paused and muted and the purchase screen appears. Wording rule (Guideline 3.1.1): never a "trial".
@MainActor
final class WiiUFreePlaySession: ObservableObject {
  @Published var showUnlock = false
  @Published private(set) var toast: String?
  /// Time left while it counts, for the readout next to the speed.
  @Published private(set) var left: TimeInterval?

  private let ledger: FreePlayLedger
  private var ticker: Timer?
  private var last = Date()
  private var toastHide: DispatchWorkItem?
  private var starting = false
  /// Left the game (or bought) before the check finished: don't start.
  private var stopped = false

  init(ledger: FreePlayLedger = IridiaUnlock.freePlay) {
    self.ledger = ledger
  }

  var isActive: Bool { ticker != nil || showUnlock }

  var backIn: TimeInterval {
    if case .locked(let backIn) = ledger.state(.wiiU) { return backIn }
    return ledger.rules.lock
  }

  func begin() {
    guard !IridiaUnlock.isUnlocked, ticker == nil, !starting else { return }
    starting = true
    stopped = false
    Task { @MainActor in
      let paid = await IridiaUnlock.confirmedUnlocked()
      starting = false
      guard !paid, ticker == nil, !stopped else { return }
      startTicking()
      await ledger.checkServerTime()
    }
  }

  private func startTicking() {
    last = Date()
    switch ledger.state(.wiiU) {
    case .available(let left):
      NSLog("[WiiU] free play: %.0f s left", left)
      self.left = left
      post(UnlockText.started(left: left, on: .wiiU))
      ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated { self?.tick() }
      }
    case .locked:
      CemuBridge.setPaused(true)
      showUnlock = true
    }
  }

  func end() {
    stopped = true
    if ticker != nil { ledger.save(.wiiU) }
    ticker?.invalidate()
    ticker = nil
    left = nil
  }

  /// Bought from the purchase screen: stop counting and let the game continue.
  func unlocked() {
    end()
    showUnlock = false   // the play screen resumes the game when the screen closes
  }

  private func tick() {
    let now = Date()
    let elapsed = now.timeIntervalSince(last)
    last = now
    if IridiaUnlock.isUnlocked { unlocked(); return }   // bought elsewhere
    guard CemuBridge.isRunning(), !CemuBridge.isPaused(), !CemuBridge.isLoadingAtBoot(), elapsed > 0 else { return }
    let event = ledger.play(min(elapsed, 5), on: .wiiU)
    if case .available(let left) = ledger.state(.wiiU) { self.left = left }
    switch event {
    case .warning:
      NSLog("[WiiU] free play: 1 minute left")
      post(UnlockText.oneMinuteLeft(on: .wiiU))
    case .ranOut:
      NSLog("[WiiU] free play: time is up, purchase screen shown")
      end()
      CemuBridge.setPaused(true)
      showUnlock = true
    case nil:
      break
    }
  }

  private func post(_ text: String) {
    withAnimation { toast = text }
    toastHide?.cancel()
    let hide = DispatchWorkItem { [weak self] in withAnimation { self?.toast = nil } }
    toastHide = hide
    DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: hide)
  }
}
#endif

struct WiiUProgressBar: View {
  let value: CGFloat

  var body: some View {
    GeometryReader { geo in
      ZStack(alignment: .leading) {
        Capsule().fill(WiiUTheme.dim.opacity(0.25))
        Capsule()
          .fill(LinearGradient(colors: [WiiUTheme.accentTop, WiiUTheme.accent], startPoint: .top, endPoint: .bottom))
          .frame(width: max(8, geo.size.width * min(1, max(0, value))))
          .animation(.easeOut(duration: 0.4), value: value)
      }
    }
    .frame(height: 8)
  }
}

struct WiiULoadingDots: View {
  @State private var phase = false

  var body: some View {
    HStack(spacing: 4) {
      ForEach(0..<3) { i in
        Circle()
          .fill(LinearGradient(colors: [WiiUTheme.accentTop, WiiUTheme.accent], startPoint: .top, endPoint: .bottom))
          .frame(width: 7, height: 7)
          .scaleEffect(phase ? 1 : 0.55)
          .opacity(phase ? 1 : 0.45)
          .animation(.easeInOut(duration: 0.5).repeatForever().delay(Double(i) * 0.16), value: phase)
      }
    }
    .onAppear { phase = true }
  }
}
