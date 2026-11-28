// SPDX-License-Identifier: GPL-2.0-or-later
//
// gc-emu: the Wii U tab's Settings, Help and Unlock Full Version screens. Unlock uses the app's one
// UnlockStore (IridiaUnlock.store), so a purchase or restore made here unlocks GameCube too, and the reverse.

#if os(iOS) && canImport(IridiaCafeCore)
import IridiaCafeCore
import IridiaStore
import SwiftUI

/// Wii U settings, stored under `cafe*` keys. The engine reads them when a game starts.
enum WiiUSettings {
  static let variableTimingDefault = true

  /// The layout for games with no layout saved yet: the earlier "GamePad screen" setting if it was changed.
  static var defaultLayout: String {
    switch UserDefaults.standard.string(forKey: "cafeGamePadScreen") {
    case "main": return WiiULayoutMode.gamePad.rawValue
    case "window": return WiiULayoutMode.pip.rawValue
    default: return WiiULayoutMode.tvOnly.rawValue
    }
  }

  /// Called just before a game starts.
  static func applyToEngine() {
    let d = UserDefaults.standard
    // Variable frame timing goes with the audio catch-up and audio stretching it was measured with on the phone;
    // turning it off turns all three off.
    let vrr = d.object(forKey: "cafeVariableTiming") == nil ? variableTimingDefault : d.bool(forKey: "cafeVariableTiming")
    for (name, value) in [("IRIDIA_VRR", "1"), ("IRIDIA_AX_CATCHUP", "4"), ("IRIDIA_AUDIO_STRETCH", "1")] {
      if vrr { setenv(name, value, 1) } else { unsetenv(name) }
    }
    if d.bool(forKey: "cafePerformanceMode") { setenv("IRIDIA_PERF_MODE", "1", 1) } else { unsetenv("IRIDIA_PERF_MODE") }
  }
}

struct WiiUSettingsView: View {
  let onUnlock: () -> Void
  let onControllers: () -> Void

  @Environment(\.dismiss) private var dismiss
  @ObservedObject private var store = IridiaUnlock.store
  @AppStorage("cafeShowSpeed") private var showSpeed = true
  @AppStorage("cafeHaptics") private var haptics = true
  @AppStorage("cafeTouchOpacity") private var touchOpacity = 0.55
  @AppStorage("cafeLessMemory") private var lessMemory = false
  @AppStorage("cafeVariableTiming") private var variableTiming = WiiUSettings.variableTimingDefault
  @AppStorage("cafePerformanceMode") private var performanceMode = false
  @AppStorage("cafeDefaultLayout") private var defaultLayout = WiiUSettings.defaultLayout
  @AppStorage("cafeShowLayoutButton") private var showLayoutButton = true
  @State private var noJit: String?
  @State private var restoreMessage: String?
  @State private var downloadsOn = WiiUDownloads.isOn

  var body: some View {
    List {
      Section {
        if IridiaUnlock.isUnlocked {
          Label(L("Full version unlocked"), systemImage: "checkmark.seal.fill")
            .foregroundStyle(WiiUTheme.ink)
        } else {
          Button(action: onUnlock) { Label(L("Unlock Full Version"), systemImage: "lock.open") }
          Button {
            Task {
              restoreMessage = nil
              restoreMessage = await store.restore() ? L("Purchase restored.") : L("No earlier purchase found for this Apple Account.")
            }
          } label: { Label(L("Restore Purchases"), systemImage: "arrow.clockwise") }
          .disabled(store.isBusy)
        }
      } header: { Text(L("Full Version")) } footer: {
        Text(restoreMessage ?? (IridiaUnlock.isUnlocked ? UnlockText.unlockedFooter : UnlockText.settingsFooter))
      }
      Section {
        Toggle(L("Show speed"), isOn: $showSpeed)
        Toggle(L("Variable frame timing"), isOn: $variableTiming)
        Toggle(L("Performance mode"), isOn: $performanceMode)
      } header: { Text(L("Speed")) } footer: {
        Text(L("Variable frame timing shows each frame as soon as it is ready, which can raise the frame rate. Performance mode skips one wait for the graphics chip each frame; it is faster, but some games may show glitches. Changes apply the next time you start a game."))
      }
      Section {
        if downloadsOn {
          LabeledContent(L("Checking"), value: WiiUDownloads.folderName)
          Button(L("Stop Checking")) { WiiUDownloads.stop(); downloadsOn = false }
        } else {
          Button(L("Check Downloads for Games")) {
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { WiiUDownloads.chooseFolder(model: WiiUModel.shared) }
          }
        }
      } header: { Text(L("Downloads")) } footer: {
        Text(L("Each time you open Iridia, it looks in the folder you chose for games and asks before moving any. GameCube games go on the GameCube shelf and Wii U games on the Wii U shelf."))
      }
      Section(L("Controls")) {
        Toggle(L("Button vibration"), isOn: $haptics)
        VStack(alignment: .leading) {
          Text(L("Touch controls visibility"))
          Slider(value: $touchOpacity, in: 0.15...1)
        }
        Text(L("Touch controls hide when you use a game controller."))
          .font(.footnote).foregroundStyle(WiiUTheme.dim)
        Button(action: onControllers) { Label(L("Game Controllers"), systemImage: "gamecontroller") }
        PadBackdropRow(console: .wiiU)
      }
      Section {
        Picker(L("Layout for new games"), selection: $defaultLayout) {
          ForEach(WiiULayoutMode.allCases) { Text($0.label).tag($0.rawValue) }
        }
        Toggle(L("Show the layout button"), isOn: $showLayoutButton)
      } header: { Text(L("Screens")) } footer: {
        Text(L("Each game remembers its own layout; change it in the game's settings, with the layout button, or in the pause menu. Touch the GamePad picture to use its touch screen.") + " " + WiiUShortcut.text)
      }
      Section {
        Toggle(L("Use less memory"), isOn: $lessMemory)
      } header: { Text(L("Memory")) } footer: {
        Text(L("Turn this on if the app closes by itself during play. It uses about 150 MB less and runs a little slower. Takes effect the next time you open the app."))
      }
      Section(L("About")) {
        LabeledContent(L("Renderer"), value: "Metal")
        LabeledContent(L("CPU"), value: L("Interpreter"))
        #if !APPSTORE
        if WiiUModel.canRunGames {
          Button("Check for JIT") { noJit = CemuBridge.noJitSelfCheck() }
          if let noJit {
            Text(noJit.hasPrefix("PASS") ? L("Passed: no code is generated at runtime.") : noJit)
              .font(.footnote).foregroundStyle(WiiUTheme.dim)
          }
        }
        #endif
        Text(L("Wii U support is experimental. Games may run slowly or show glitches. Based on Cemu (MPL 2.0)."))
          .font(.footnote).foregroundStyle(WiiUTheme.dim)
      }
    }
    .foregroundStyle(WiiUTheme.ink)
    .menuClose(title: L("Wii U Settings")) { dismiss() }
    .wiiUScreen()
  }
}

/// One game's settings, from the Wii U library: its screen layout, the on-screen buttons and motion.
struct WiiUGameSettingsView: View {
  let game: WiiUGame
  @Environment(\.dismiss) private var dismiss
  @State private var prefs: WiiUScreenPrefs

  init(game: WiiUGame) {
    self.game = game
    _prefs = State(initialValue: WiiUScreenPrefs.load(game.settingsKey, titleId: game.title.titleId))
  }

  var body: some View {
    List {
      Section {
        WiiUScreenOptions(prefs: $prefs, portrait: WiiUScreenModel.portrait)
          .padding(.vertical, 6)
      } header: { Text(L("Screens")) } footer: {
        Text(L("Saved for this game. You can also change the layout while playing, with the layout button or in the pause menu.") + " " + WiiUShortcut.text)
      }
    }
    .foregroundStyle(WiiUTheme.ink)
    .navigationTitle(game.name)
    .navigationBarTitleDisplayMode(.inline)
    .menuClose { dismiss() }
    .onChange(of: prefs) { _, p in p.save(game.settingsKey) }
    .wiiUScreen()
  }
}

struct WiiUHelpView: View {
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    List {
      Section(L("Adding a game")) {
        Text(L("1. Tap + at the top, then Choose a Game File, and pick your own game. Or copy it with the Files app into the Wii U folder."))
        Text(L("2. Disc images (.wux, .wud), .wua files and installed game folders all work. Add updates and extra content the same way. Homebrew programs (.rpx) work too, and ZIP or 7Z files are unpacked for you. Installed game folders need their title.tik file."))
        Text(L("3. Disc images also need the key for your own disc. Tap Play and Iridia asks for it, or add keys.txt the same way."))
        Text(String(format: L("4. If you used the Files app (%@), come back here and tap the refresh button."), WiiUModel.filesPath))
        Text(L("5. To add games you download, tap + and then Check Downloads for Games, and choose your Downloads folder. Iridia asks before adding anything it finds there."))
      }
      Section(L("Controls")) {
        Text(L("Touch controls follow the GamePad layout. A quick tap on a stick clicks it. Using a game controller hides the touch controls."))
        Text(L("Tap the pause button at the top right for the pause menu."))
      }
      Section(L("Free play")) {
        Text(UnlockText.join(UnlockText.freePlay, L("Time in the pause menu doesn't count.")))
      }
      Section(L("About Wii U support")) {
        Text(L("Wii U support is experimental. It needs a device with at least 4 GB of memory. On 4 GB devices, lighter games may run, and large games like Breath of the Wild may not run or may close. Speed depends on the game and on how warm the device is."))
        Text(L("Online features are not available."))
      }
    }
    .foregroundStyle(WiiUTheme.ink)
    .menuClose(title: L("Help")) { dismiss() }
    .wiiUScreen()
  }
}

/// Adding a Wii U game with the Files app, step by step (the Wii U tab's version of the GameCube shelf's guide).
struct WiiUFilesGuideView: View {
  @Environment(\.dismiss) private var dismiss

  private var steps: [String] {
    let device = UIDevice.current.userInterfaceIdiom == .pad ? L("On My iPad") : L("On My iPhone")
    return [
      L("Open the Files app."),
      L("Go to where your game is (for example Downloads or iCloud Drive)."),
      L("Press and hold the game file or folder."),
      L("Tap Move."),
      String(format: L("Tap %1$@, then the %2$@ folder, then the %3$@ folder."), device, FilesAppNames.appFolder, WiiUModel.folderName),
      String(format: L("Tap Move, then come back to %@ and tap the refresh button."), FilesAppNames.appFolder),
    ]
  }

  var body: some View {
    List {
      Section(L("Steps")) {
        ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
          Text("\(index + 1). \(step)")
        }
      }
      Section(L("Where games go")) {
        Text(WiiUModel.filesPath)
        Text(L("WUA files, game folders, updates and homebrew (.rpx) work as they are, and ZIP or 7Z files are unpacked the next time you open the Wii U tab. Disc images (.wux, .wud) also need your own disc's key: tap Play and Iridia asks for it."))
          .font(.footnote)
          .foregroundStyle(WiiUTheme.dim)
      }
      Section {
        Button {
          let path = WiiUModel.shared.gamesDir.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""
          if let url = URL(string: "shareddocuments://" + path) { UIApplication.shared.open(url) }
        } label: {
          Label(L("Open the Files App"), systemImage: "arrow.up.forward.app")
        }
      }
    }
    .foregroundStyle(WiiUTheme.ink)
    .menuClose(title: L("Add Games with Files"), large: false) { dismiss() }
    .wiiUScreen()
  }
}

/// Shown when Play is tapped on a disc image (.wux, .wud) that no key in keys.txt opens yet. The player pastes
/// their disc's key or picks a keys.txt; the shelf is scanned again and the game starts if the key fits.
struct WiiUDiscKeyView: View {
  let game: WiiUGame
  @ObservedObject private var model = WiiUModel.shared
  @Environment(\.dismiss) private var dismiss
  @State private var key = ""
  @State private var message: String?
  @State private var checking = false
  @FocusState private var typing: Bool

  var body: some View {
    List {
      Section {
        Text(String(format: L("%@ is a disc image. To open it, Iridia needs the key for your own disc."), game.name))
      }
      Section {
        TextField(L("Disc key"), text: $key, axis: .vertical)
          .font(.system(.body, design: .monospaced))
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .keyboardType(.asciiCapable)
          .submitLabel(.done)
          .focused($typing)
          .onChange(of: key) { _, text in
            // A vertical field takes Return as a new line; treat it as Add Key instead.
            if text.contains("\n") { key = text.replacingOccurrences(of: "\n", with: ""); add(key) }
          }
        PasteButton(payloadType: String.self) { strings in
          Task { @MainActor in key = strings.first ?? "" }
        }
        Button(L("Add Key")) { add(key) }
          .fontWeight(.semibold)
          .foregroundStyle(WiiUTheme.accent)
          .disabled(checking || key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      } header: {
        Text(L("Paste the Key"))
      } footer: {
        Text(L("32 characters, using 0 to 9 and A to F."))
      }
      Section {
        Button(L("Choose keys.txt")) { chooseKeysFile() }
          .foregroundStyle(WiiUTheme.accent)
          .disabled(checking)
      } footer: {
        Text(L("A text file with one key per line. Iridia keeps the keys in keys.txt in the Wii U folder."))
      }
      if checking {
        Section { HStack(spacing: 10) { ProgressView(); Text(L("Checking the key…")) } }
      } else if let message {
        Section { Text(message).foregroundStyle(WiiUTheme.warning) }
      }
    }
    .foregroundStyle(WiiUTheme.ink)
    .onAppear {
      if let pending = model.keyMessage {
        message = pending
        model.keyMessage = nil
      }
    }
    .navigationTitle(L("Disc Key Needed"))
    .navigationBarTitleDisplayMode(.inline)
    .menuClose { dismiss() }
    .wiiUScreen()
  }

  private func chooseKeysFile() {
    typing = false
    GameFilePicker.present(types: [.plainText, .data]) { urls in
      guard let url = urls.first else { return }
      let accessed = url.startAccessingSecurityScopedResource()
      defer { if accessed { url.stopAccessingSecurityScopedResource() } }
      guard let text = WiiUImport.readText(url) else {
        message = L("That file couldn't be read. Choose a text file with your disc's key.")
        return
      }
      add(text)
    }
  }

  /// Saves the key, scans the shelf again, and starts the game if the key opens it.
  private func add(_ text: String) {
    typing = false
    message = nil
    // The common key is the same on every console and never opens a disc: say so instead of saving it.
    let lines = text.split(whereSeparator: \.isNewline)
    let kept = lines.filter { line in WiiUImport.key(in: line).map { !CemuBridge.isCommonKey($0) } ?? true }
    if kept.count < lines.count, !kept.contains(where: { WiiUImport.key(in: $0) != nil }) {
      message = L("That's the Wii U common key, not a disc key. Each disc has its own key: enter the disc key for this copy.")
      return
    }
    do { _ = try model.addDiscKeys(kept.joined(separator: "\n")) } catch {
      message = error.localizedDescription
      return
    }
    checking = true
    model.rescan {
      checking = false
      if let opened = model.games.first(where: { $0.id == game.id }), !opened.needsKey {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { model.play(opened) }
      } else {
        message = L("Saved, but this key doesn't unlock this game. Check that it's the disc key for this copy.")
      }
    }
  }
}

/// "Unlock Full Version" in the Wii U tab's look. Shown when a free play session ends and from the tab's header
/// and Settings. Same product, purchase and restore as the GameCube screen.
struct WiiUUnlockView: View {
  enum Context: Equatable {
    /// The free minutes ran out during a game.
    case timeUp(backIn: TimeInterval)
    /// Opening a game when the Wii U's free minutes are used up.
    case locked(backIn: TimeInterval)
    case browsing
  }

  let context: Context
  /// Called after a successful purchase or restore.
  let onUnlocked: () -> Void
  /// "Not now" (browsing) or "Quit Game" (session ended).
  let onDismiss: () -> Void

  @ObservedObject private var store = IridiaUnlock.store
  @State private var message: String?

  private var buyText: String {
    guard let price = store.product?.displayPrice else { return L("Unlock Full Version") }
    return String(format: L("Unlock for %@"), price)
  }

  private var title: String {
    switch context {
    case .timeUp: UnlockText.timeUpTitle
    case .locked(let backIn): UnlockText.lockedTitle(backIn)
    case .browsing: L("Unlock Full Version")
    }
  }

  private var bodyText: String {
    switch context {
    case .timeUp(let backIn): UnlockText.wiiUTimeUpBody(backIn: backIn)
    case .locked: UnlockText.lockedBody(on: .wiiU)
    case .browsing: UnlockText.summary + "\n\n" + UnlockText.freePlay
    }
  }

  private var isTimeUp: Bool {
    if case .timeUp = context { return true }
    return false
  }

  var body: some View {
    ZStack {
      WiiUTheme.stage
      ScrollView {
        VStack(spacing: 18) {
          WiiUMark(size: 96)
            .padding(.top, 36)
            .accessibilityHidden(true)

          VStack(spacing: 8) {
            Text(title)
              .font(.system(size: 28, weight: .bold))
              .foregroundStyle(WiiUTheme.ink)
              .multilineTextAlignment(.center)
            Text(bodyText)
              .font(.system(size: 15))
              .foregroundStyle(WiiUTheme.soft)
              .multilineTextAlignment(.center)
          }
          .padding(.horizontal, 24)

          VStack(alignment: .leading, spacing: 12) {
            ForEach(UnlockText.benefits, id: \.1) { benefit($0.0, $0.1) }
          }
          .padding(18)
          .frame(maxWidth: .infinity, alignment: .leading)
          .wiiUSurface(radius: 24)
          .padding(.horizontal, 20)

          VStack(spacing: 12) {
            Button {
              Task {
                message = nil
                switch await store.purchase() {
                case .unlocked: onUnlocked()
                case .cancelled: break
                case .pending: message = L("Waiting for approval. The full version unlocks as soon as it's approved.")
                case .failed(let why): message = why
                }
              }
            } label: {
              HStack(spacing: 8) {
                if store.isBusy { ProgressView().tint(WiiUTheme.onAccent) }
                Text(buyText)
              }
              .font(.system(size: 18, weight: .bold))
              .foregroundStyle(WiiUTheme.onAccent)
              .frame(maxWidth: .infinity, minHeight: 58)
              .wiiUSurface(radius: 29, prominent: true)
            }
            .buttonStyle(WiiUPress())
            .disabled(store.isBusy)

            HStack(spacing: 12) {
              Button {
                Task {
                  message = nil
                  if await store.restore() { onUnlocked() } else { message = L("No earlier purchase found for this Apple Account.") }
                }
              } label: {
                Text(L("Restore Purchases")).frame(maxWidth: .infinity, minHeight: 50).wiiUSurface(radius: 25)
              }
              Button(action: onDismiss) {
                Text(isTimeUp ? L("Quit Game") : L("Not now"))
                  .frame(maxWidth: .infinity, minHeight: 50).wiiUSurface(radius: 25)
              }
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(WiiUTheme.accent)
            .buttonStyle(WiiUPress())
            .disabled(store.isBusy)

            if let message {
              Text(message)
                .font(.system(size: 14))
                .foregroundStyle(WiiUTheme.warning)
                .multilineTextAlignment(.center)
            }
          }
          .padding(.horizontal, 20)

          Text(L("Payment is charged to your Apple Account. The purchase is linked to your Apple Account and can be restored on your other devices."))
            .font(.system(size: 12))
            .foregroundStyle(WiiUTheme.dim)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 28)
            .padding(.bottom, 30)
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
      }
    }
    .task { if store.product == nil { await store.loadProduct() } }
  }

  private func benefit(_ symbol: String, _ text: String) -> some View {
    HStack(spacing: 12) {
      Image(systemName: symbol)
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(WiiUTheme.accent)
        .frame(width: 26)
      Text(text).font(.system(size: 15, weight: .medium)).foregroundStyle(WiiUTheme.ink)
    }
  }
}
#endif
