// SPDX-License-Identifier: GPL-2.0-or-later
//
// The 3DS shelf: each program's own icon on a card, the centred one's details below. The header and tab bar
// belong to IridiaHomeView.

#if os(iOS) && canImport(IridiaCtrCore)
import IridiaCtrCore
import SwiftUI

struct CtrHomeView: View {
  @ObservedObject private var router = HomeRouter.shared
  @ObservedObject private var model = CtrModel.shared
  @State private var centred: String?
  @State private var sheet: Sheet?
  @State private var showUnlock = false
  @State private var controllerScope = UUID()
  @State private var artworkRequest: ArtworkRequest<CtrGame>?
  @State private var pendingDelete: CtrGame?
  @State private var gameSettings: CtrGame?
  @State private var artworkVersion = 0
  @Environment(\.verticalSizeClass) private var verticalSizeClass
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.homeScreenSize) private var screen

  private var isLandscapePhone: Bool { verticalSizeClass == .compact }
  private var u: CGFloat { isLandscapePhone ? 1 : ShelfScale.value(screen, regular: horizontalSizeClass == .regular) }
  private var card: CGFloat { (isLandscapePhone ? 170 : horizontalSizeClass == .regular ? 240 : 200) * u }

  private var ordered: [CtrGame] {
    let played = CtrLastPlayed.all()
    return model.games.sorted {
      let a = played[StablePath.key($0.id)] ?? .distantPast, b = played[StablePath.key($1.id)] ?? .distantPast
      return a != b ? a > b : $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
    }
  }

  private var current: CtrGame? { ordered.first { $0.id == centred } ?? ordered.first }

  enum Sheet: String, Identifiable { case settings, help, controls; var id: String { rawValue } }

  var body: some View {
    ZStack {
      if isLandscapePhone {
        VStack(spacing: 0) {
          Color.clear.frame(height: HomeMetrics.headerHeight(u))
          HStack(spacing: 0) {
            shelfOrEmpty.frame(maxHeight: .infinity)
            VStack(spacing: 0) {
              Spacer(minLength: 0)
              details
              Spacer(minLength: 8)
              Color.clear.frame(height: HomeMetrics.tabBarHeight(u))
            }
            .frame(width: HomeMetrics.landscapeColumn)
          }
        }
      } else {
        VStack(spacing: 0) {
          Color.clear.frame(height: HomeMetrics.headerHeight(u) + HomeMetrics.tallPhoneOffset(screen, regular: horizontalSizeClass == .regular))
          caption
          shelfOrEmpty.frame(height: card + 40 * u)
          details.frame(maxWidth: 480 * u)
          Spacer(minLength: 12)
          Color.clear.frame(height: HomeMetrics.tabBarHeight(u))
        }
      }
      if model.importing {
        ProgressView().controlSize(.large).tint(CtrTheme.accent)
          .padding(28).ctrSurface(radius: 22)
      }
    }
    .onAppear {
      model.start()
      #if !APPSTORE
      // -ctrControls YES opens the controls screen, -ctrOpen settings|help|unlock another screen (screenshots).
      if UserDefaults.standard.bool(forKey: "ctrControls") {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { sheet = .controls }
      }
      if let open = UserDefaults.standard.string(forKey: "ctrOpen") {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
          if open == "unlock" { showUnlock = true } else { sheet = Sheet(rawValue: open) }
        }
      }
      #endif
    }
    .onChange(of: router.system) { _, system in if system == .ctr { model.rescan() } }
    .onChange(of: model.games) { _, _ in
      if centred == nil || !model.games.contains(where: { $0.id == centred }) { centred = ordered.first?.id }
      autoplay()
    }
    .onChange(of: model.playing) { _, playing in
      router.homeCovered = playing != nil
      if playing == nil { router.lift() }
    }
    .controllerScope(controllerScope, active: router.system == .ctr)
    .onHomeAction(.ctr) { action in
      switch action {
      case .chooseFile: model.chooseGameFiles()
      case .filesGuide, .help: sheet = .help
      case .controllers: sheet = .controls
      case .settings: sheet = .settings
      case .unlock: showUnlock = true
      default: break
      }
    }
    .sheet(item: $sheet) { which in
      Group {
        switch which {
        case .settings:
          NavigationStack {
            CtrSettingsView(onUnlock: { sheet = nil; showUnlock = true }, onControllers: { sheet = .controls },
                            onHelp: { sheet = .help })
          }
        case .help: NavigationStack { CtrHelpView() }
        case .controls: CtrControllersView()
        }
      }
      .environment(\.menuLook, .ctr)
      .claimsController()
    }
    .fullScreenCover(isPresented: $showUnlock) {
      CtrUnlockView(context: .browsing, onUnlocked: { showUnlock = false }, onDismiss: { showUnlock = false })
        .claimsController()
    }
    .iridiaAlert(item: shelfNotice, look: .ctr, title: { _ in CL("Some Files Weren't Added") }, message: { $0 })
    .fullScreenCover(item: $model.playing) { game in CtrPlayView(game: game) }
    .artworkPicker($artworkRequest) { game, data in CtrArtwork.setCustom(data, for: game) }
    .onReceive(NotificationCenter.default.publisher(for: CtrArtwork.changed)) { _ in artworkVersion += 1 }
    .sheet(item: $gameSettings) { game in CtrGameSettingsView(game: game).claimsController() }
    .iridiaAlert(item: $pendingDelete, look: .ctr, title: { _ in L("Delete Game?") },
                 message: { game in String(format: L("Delete %@? You can't undo this."), game.name) },
                 buttons: { game in [IridiaAlertButton(L("Delete"), .destructive) { model.delete(game) }, .cancel()] })
  }

  /// Held back while a game is playing, so a rescan never puts it over the game; it shows on return.
  private var shelfNotice: Binding<String?> {
    Binding(get: { model.playing == nil ? model.notice : nil }, set: { model.notice = $0 })
  }

  @ViewBuilder private func menu(_ game: CtrGame) -> some View {
    Button { play(game) } label: { Label(L("Play"), systemImage: "play.fill") }
    Button { gameSettings = game } label: { Label(L("Game settings"), systemImage: "slider.horizontal.3") }
    Button { artworkRequest = ArtworkRequest(target: game, source: .photos) } label: {
      Label(L("Choose Cover Image…"), systemImage: "photo")
    }
    Button { artworkRequest = ArtworkRequest(target: game, source: .file) } label: {
      Label(L("Choose Cover File…"), systemImage: "folder")
    }
    if CtrArtwork.hasCustom(game) {
      Button { CtrArtwork.removeCustom(for: game) } label: { Label(L("Reset Cover"), systemImage: "arrow.uturn.backward") }
    }
    Button(role: .destructive) { pendingDelete = game } label: { Label(L("Delete"), systemImage: "trash") }
  }

  private var caption: some View {
    Text(String.localizedStringWithFormat(CL("Your 3DS shelf · %d games"), model.games.count).uppercased())
      .font(.system(size: 13 * u, weight: .medium))
      .tracking(1.5 * u)
      .foregroundStyle(CtrTheme.dim)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 20 * u)
      .padding(.top, 14 * u)
  }

  @ViewBuilder private var shelfOrEmpty: some View {
    if ordered.isEmpty {
      Button { model.chooseGameFiles() } label: {
        VStack(spacing: 12 * u) {
          Image(systemName: "plus").font(.system(size: 34 * u, weight: .semibold))
          Text(CL("Add a game")).font(.system(size: 15 * u, weight: .semibold))
        }
        .foregroundStyle(CtrTheme.accent)
        .frame(width: card, height: card)
        .background(RoundedRectangle(cornerRadius: 26 * u, style: .continuous)
          .strokeBorder(CtrTheme.accent.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [7, 6])))
        .ctrSurface(radius: 26 * u)
      }
      .buttonStyle(SpringPressStyle())
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      GeometryReader { geo in
        ScrollView(.horizontal, showsIndicators: false) {
          LazyHStack(spacing: 18 * u) {
            ForEach(ordered) { game in
              CtrGameCard(game: game, size: card, centred: game.id == current?.id, artworkVersion: artworkVersion)
                .scrollTransition(.interactive, axis: .horizontal) { v, phase in
                  v.scaleEffect(1 - abs(phase.value) * 0.2).opacity(1 - abs(phase.value) * 0.35)
                }
                .onTapGesture {
                  if game.id == current?.id { play(game) }
                  else { withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { centred = game.id } }
                }
                .contextMenu { menu(game) }
            }
          }
          .scrollTargetLayout()
          .padding(.vertical, 12 * u)
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $centred, anchor: .center)
        .safeAreaPadding(.horizontal, max(16, (geo.size.width - card) / 2))
        .sensoryFeedback(.selection, trigger: centred) { _, _ in IridiaHaptics.enabled }
      }
      .frame(height: card + 24 * u)
    }
  }

  private var details: some View {
    VStack(spacing: 6 * u) {
      if let game = current {
        Text(game.name)
          .font(.system(size: 26 * u, weight: .bold))
          .foregroundStyle(CtrTheme.ink)
          .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.7)
        Text(kindText(game))
          .font(.system(size: 14 * u))
          .foregroundStyle(CtrTheme.soft)
        Button { play(game) } label: {
          Label(CL("Play"), systemImage: "play.fill")
            .font(.system(size: 18 * u, weight: .bold))
            .foregroundStyle(CtrTheme.onAccent)
            .frame(maxWidth: .infinity, minHeight: 58 * u)
            .ctrSurface(radius: 29 * u, prominent: true)
        }
        .buttonStyle(SpringPressStyle())
        .padding(.horizontal, 20 * u)
        .padding(.top, 14 * u)
      } else {
        Text(model.scanning ? CL("Looking for games") : CL("Your 3DS shelf is empty"))
          .font(.system(size: 26 * u, weight: .bold))
          .foregroundStyle(CtrTheme.ink)
          .multilineTextAlignment(.center)
          .padding(.horizontal, 20 * u)
        Text(CL("Add homebrew or a game you dumped from your own 3DS."))
          .font(.system(size: 14 * u))
          .foregroundStyle(CtrTheme.soft)
          .multilineTextAlignment(.center)
          .padding(.horizontal, 24 * u)
        Button { model.chooseGameFiles() } label: {
          Label(CL("Choose a Game File"), systemImage: "doc.badge.plus")
            .font(.system(size: 16 * u, weight: .bold))
            .foregroundStyle(CtrTheme.onAccent)
            .frame(maxWidth: .infinity, minHeight: 58 * u)
            .ctrSurface(radius: 29 * u, prominent: true)
        }
        .buttonStyle(SpringPressStyle())
        .padding(.horizontal, 20 * u)
        .padding(.top, 14 * u)
      }
    }
    .padding(.top, 8 * u)
  }

  private func kindText(_ game: CtrGame) -> String {
    switch game.kind {
    case .homebrew: return CL("Homebrew")
    case .cartridge: return CL("Game card dump")
    case .installed: return CL("Installed")
    }
  }

  private func play(_ game: CtrGame) { router.launch { model.play(game) } }

  private func autoplay() {
    #if !APPSTORE
    guard model.playing == nil, let want = UserDefaults.standard.string(forKey: "ctrAutoplay"),
          let game = model.games.first(where: { $0.name.localizedCaseInsensitiveContains(want) }) else { return }
    UserDefaults.standard.removeObject(forKey: "ctrAutoplay")
    NSLog("[3DS] test hook: starting %@", game.name)
    model.play(game)
    #endif
  }
}

struct CtrGameCard: View {
  let game: CtrGame
  let size: CGFloat
  let centred: Bool
  /// Changes when a cover is picked or reset, so the card reads it again.
  var artworkVersion = 0

  var body: some View {
    ZStack {
      RoundedRectangle(cornerRadius: size * 0.14, style: .continuous)
        .fill(LinearGradient(colors: [CtrTheme.surfaceTop, CtrTheme.surfaceBottom], startPoint: .topLeading, endPoint: .bottomTrailing))
        .background(RoundedRectangle(cornerRadius: size * 0.14, style: .continuous).fill(CtrTheme.stageTop))
      if let custom = CtrArtwork.custom(game) {
        Image(uiImage: custom)
          .resizable()
          .interpolation(.high)
          .scaledToFill()
          .frame(width: size, height: size)
          .clipShape(RoundedRectangle(cornerRadius: size * 0.14, style: .continuous))
      } else if let icon = game.icon {
        Image(uiImage: icon)
          .resizable()
          .interpolation(.medium)
          .frame(width: size * 0.62, height: size * 0.62)
          .clipShape(RoundedRectangle(cornerRadius: size * 0.08, style: .continuous))
      } else {
        Image(systemName: "gamecontroller.fill")
          .font(.system(size: size * 0.3))
          .foregroundStyle(CtrTheme.accent)
      }
    }
    .frame(width: size, height: size)
    .overlay(RoundedRectangle(cornerRadius: size * 0.14, style: .continuous)
      .strokeBorder(LinearGradient(colors: [CtrTheme.rimTop, CtrTheme.rimBottom], startPoint: .top, endPoint: .bottom), lineWidth: 1.5))
    .shadow(color: CtrTheme.accent.opacity(centred ? 0.30 : 0.08), radius: centred ? 18 : 8, y: 8)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(game.name)
    .accessibilityAddTraits(.isButton)
    .id(artworkVersion)
  }
}

struct CtrHelpView: View {
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    List {
      Section(CL("Adding games")) {
        Text(CL("Put homebrew (.3dsx) and games you dumped from your own 3DS (.3ds, .cci, .cia) in the 3DS folder in Files, or tap Choose a Game File."))
        Text(CL("Iridia plays decrypted games only. Decrypt your games with your own 3DS before adding them."))
      }
      Section(CL("Playing")) {
        Text(CL("Touch the bottom screen to use the 3DS touch screen. The house button opens the menu, with save states, layouts and fast forward."))
        Text(CL("Game controllers work as soon as you press a button. Press Menu and Options together to open the menu."))
      }
    }
    .foregroundStyle(CtrTheme.ink)
    .navigationTitle(CL("3DS Help"))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar { ToolbarItem(placement: .confirmationAction) { Button(CL("Done")) { dismiss() } } }
    .ctrScreen()
  }
}
#endif
