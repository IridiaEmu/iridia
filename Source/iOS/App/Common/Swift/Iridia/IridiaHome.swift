// SPDX-License-Identifier: GPL-2.0-or-later

#if os(iOS)
import Combine
import IridiaStore
import SwiftUI
import UIKit
#if canImport(IridiaCafeCore)
import IridiaCafeCore
#endif

enum HomeSystem: Int, CaseIterable, Identifiable {
  case gameCube, wii, wiiU
  #if canImport(IridiaCtrCore)
  case ctr
  #endif
  var id: Int { rawValue }

  static var available: [HomeSystem] {
    #if canImport(IridiaCafeCore)
    return allCases
    #else
    return [.gameCube, .wii]
    #endif
  }
}

enum HomeAction {
  case chooseFile, filesGuide, checkDownloads, chooseDownloads, stopDownloads
  case settings, help, saves, controllers, unlock
}

@MainActor final class HomeRouter: ObservableObject {
  static let shared = HomeRouter()

  @Published private(set) var system: HomeSystem = .gameCube
  let actions = PassthroughSubject<(HomeSystem, HomeAction), Never>()

  static var switchAnimation: Animation {
    UIAccessibility.isReduceMotionEnabled ? .easeInOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.88)
  }

  #if !APPSTORE
  /// Test hooks: -homeTab 0|1|2 opens GameCube, Wii or Wii U. -removeTestGames YES deletes the made-up test games
  /// (names starting "GC Test", "Wii Test", "WiiU Test", and the 3DS test files) from the game folders before the shelves load.
  private init() {
    if UserDefaults.standard.bool(forKey: "removeTestGames") { Self.removeTestGames() }
    if UserDefaults.standard.bool(forKey: "formatReport") {
      DispatchQueue.main.asyncAfter(deadline: .now() + 12) { Self.writeFormatReport() }
    }
    let raw = UserDefaults.standard.integer(forKey: "homeTab")
    if raw > 0, let tab = HomeSystem(rawValue: raw), HomeSystem.available.contains(tab) {
      DispatchQueue.main.async { self.select(tab, animated: false) }
    }
    #if canImport(IridiaCtrCore)
    // -ctrTab YES (or -ctrAutoplay <name>) opens on the 3DS tab.
    let d = UserDefaults.standard
    if d.bool(forKey: "ctrTab") || d.string(forKey: "ctrAutoplay") != nil {
      system = .ctr
      IridiaAlert.tabLook = .ctr
    }
    #endif
  }

  /// -formatReport YES: Documents/format-report.txt lists every GameCube and Wii file the library read (title, ID,
  /// system, what it needs), and every Wii U game, so a run can check each format without opening each one.
  private static func writeFormatReport() {
    var lines: [String] = []
    for item in TVLibraryBridge.currentGames() {
      let name = URL(fileURLWithPath: item.filePath).lastPathComponent
      let needs = item.isWiiWAD ? "WAD (not supported)" : (item.isWiiTitle && item.needsWiiKey() ? "needs key file" : "ok")
      lines.append("\(item.isWiiTitle ? "Wii" : "GameCube") | \(name) | \(item.title) | \(item.gameID) | \(needs)")
    }
    #if canImport(IridiaCafeCore)
    for game in WiiUModel.shared.games {
      let name = URL(fileURLWithPath: game.id).lastPathComponent
      let art = WiiUArtwork.image(game.title) != nil ? "icon" : "no icon"
      lines.append("Wii U | \(name) | \(game.name) | \(String(format: "%016llx", game.title.titleId)) | \(game.title.format) | \(art)")
    }
    #endif
    let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("format-report.txt")
    try? lines.sorted().joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
  }

  private static func removeTestGames() {
    let fm = FileManager.default
    let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
    try? fm.removeItem(at: docs.appendingPathComponent("format-report.txt"))
    for folder in ["GameCube", "Games", "Wii", "Wii U", "3DS"] {
      let dir = docs.appendingPathComponent(folder)
      for name in (try? fm.contentsOfDirectory(atPath: dir.path)) ?? []
      where ["GC Test", "Wii Test", "WiiU Test", "CXI Test", "Damaged Test", "Encrypted Test"].contains(where: name.hasPrefix) {
        try? fm.removeItem(at: dir.appendingPathComponent(name))
      }
    }
  }
  #endif

  func select(_ system: HomeSystem, animated: Bool = true) {
    guard system != self.system else { return }
    switch system {
    case .gameCube: IridiaAlert.tabLook = .gameCube
    case .wii: IridiaAlert.tabLook = .wii
    case .wiiU: IridiaAlert.tabLook = .wiiU
    #if canImport(IridiaCtrCore)
    case .ctr: IridiaAlert.tabLook = .ctr
    #endif
    }
    if animated {
      withAnimation(Self.switchAnimation) { self.system = system }
    } else {
      self.system = system
    }
  }

  func send(_ action: HomeAction) { actions.send((system, action)) }

  /// Fades the home screen to black (the game's first frame) before a game opens, and back when it closes.
  @Published private(set) var curtain = false
  var homeCovered = false

  func launch(_ start: @escaping () -> Void) {
    withAnimation(.easeIn(duration: 0.2)) { curtain = true }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
      var instant = Transaction()
      instant.disablesAnimations = true
      withTransaction(instant) { start() }
      // Nothing opened (a picker or a warning came up instead): show the shelf again.
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
        if !self.homeCovered { self.lift() }
      }
    }
  }

  func lift() {
    guard curtain else { return }
    withAnimation(.easeOut(duration: 0.4)) { curtain = false }
  }
}

extension View {
  func onHomeAction(_ system: HomeSystem, perform: @escaping (HomeAction) -> Void) -> some View {
    onReceive(HomeRouter.shared.actions) { target, action in
      if target == system { perform(action) }
    }
  }

  /// Like `controllerScope`, but only while `active`: the shelves stay alive behind the one showing.
  func controllerScope(_ id: UUID, active: Bool) -> some View {
    modifier(ActiveControllerScope(id: id, active: active))
  }
}

private struct ActiveControllerScope: ViewModifier {
  let id: UUID
  let active: Bool

  func body(content: Content) -> some View {
    content
      .onAppear { if active { ControllerFocusCoordinator.shared.push(id) } }
      .onDisappear { ControllerFocusCoordinator.shared.pop(id) }
      .onChange(of: active) { _, on in
        if on { ControllerFocusCoordinator.shared.push(id) } else { ControllerFocusCoordinator.shared.pop(id) }
      }
  }
}

struct HomeTheme {
  let ink: Color
  let soft: Color
  let icon: Color
  let prominent: Color
  let onProminent: Color
  let selection: Color
  let onSelection: Color
  let glassTint: Color
  let solid: Color

  private static func dynamic(_ light: UIColor, _ dark: UIColor) -> Color {
    Color(UIColor { $0.userInterfaceStyle == .dark ? dark : light })
  }

  static func of(_ system: HomeSystem) -> HomeTheme {
    switch system {
    case .gameCube:
      return HomeTheme(ink: IridiaGlass.ink, soft: IridiaGlass.soft, icon: .white,
                       prominent: Color(red: 0.61, green: 0.55, blue: 1.0),
                       onProminent: Color(red: 0.07, green: 0.04, blue: 0.20),
                       selection: Color(red: 0.40, green: 0.33, blue: 0.92), onSelection: .white,
                       glassTint: Color(red: 0.31, green: 0.24, blue: 0.75).opacity(0.22),
                       solid: Color(red: 0.15, green: 0.11, blue: 0.36))
    case .wii:
      return HomeTheme(ink: WiiTheme.ink, soft: WiiTheme.soft, icon: WiiTheme.accent,
                       prominent: WiiTheme.accent, onProminent: WiiTheme.onAccent,
                       selection: WiiTheme.selection, onSelection: WiiTheme.onAccent,
                       glassTint: dynamic(UIColor(white: 1, alpha: 0.45), UIColor(white: 1, alpha: 0.06)),
                       solid: dynamic(UIColor(white: 0.985, alpha: 1), UIColor(white: 0.17, alpha: 1)))
    case .wiiU:
      #if canImport(IridiaCafeCore)
      return HomeTheme(ink: WiiUTheme.ink, soft: WiiUTheme.soft, icon: WiiUTheme.accent,
                       prominent: WiiUTheme.accent, onProminent: WiiUTheme.onAccent,
                       selection: WiiUTheme.accent, onSelection: WiiUTheme.onAccent,
                       glassTint: dynamic(UIColor(white: 1, alpha: 0.45), UIColor(white: 1, alpha: 0.06)),
                       solid: dynamic(UIColor(red: 0.99, green: 0.995, blue: 1, alpha: 1),
                                      UIColor(red: 0.08, green: 0.12, blue: 0.21, alpha: 1)))
      #else
      return of(.wii)
      #endif
    #if canImport(IridiaCtrCore)
    case .ctr:
      return HomeTheme(ink: CtrTheme.ink, soft: CtrTheme.soft, icon: CtrTheme.accent,
                       prominent: CtrTheme.accent, onProminent: CtrTheme.onAccent,
                       selection: CtrTheme.accent, onSelection: CtrTheme.onAccent,
                       glassTint: CtrTheme.glassTint, solid: CtrTheme.solid)
    #endif
    }
  }
}

enum HomeMetrics {
  static func headerHeight(_ u: CGFloat) -> CGFloat { 52 * u }
  /// Space kept above the system tab bar, which the safe area already leaves out.
  static func tabBarHeight(_ u: CGFloat) -> CGFloat { 8 * u }
  static let landscapeColumn: CGFloat = 380
  /// Portrait is laid out for 6.3-inch phones; taller ones move the shelf down by part of the extra height.
  static func tallPhoneOffset(_ screen: CGSize, regular: Bool) -> CGFloat {
    regular ? 0 : max(0, (screen.height - 780) * 0.45)
  }
}

/// The consoles as system tabs. Each shelf stays alive once shown, so switching back shows its art and scroll
/// position as they were. Saves, Controllers and Help sit in the same bar but open their screen instead of a tab.
struct IridiaHomeView<GameCube: View, Wii: View, WiiU: View>: View {
  @ViewBuilder let gameCube: () -> GameCube
  @ViewBuilder let wii: () -> Wii
  @ViewBuilder let wiiU: () -> WiiU

  @ObservedObject private var router = HomeRouter.shared
  @Environment(\.homeScreenSize) private var screen
  @Environment(\.verticalSizeClass) private var verticalSizeClass
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorScheme) private var colorScheme

  private var isLandscapePhone: Bool { verticalSizeClass == .compact }
  private var u: CGFloat { isLandscapePhone ? 1 : ShelfScale.value(screen, regular: horizontalSizeClass == .regular) }

  @State private var pressedAction: HomeTab?

  private var selection: Binding<HomeTab> {
    Binding {
      pressedAction ?? .system(router.system)
    } set: { tab in
      switch tab {
      case .system(let system):
        pressedAction = nil
        router.select(system, animated: false)
      case .action(let action):
        // The bar has already moved to the action tab. Move it back first, so the page that
        // opens the screen is on screen again when the action arrives.
        pressedAction = tab
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
          pressedAction = nil
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { router.send(action) }
        }
      }
    }
  }

  var body: some View {
    ZStack {
      TabView(selection: selection) {
        ForEach(HomeSystem.available) { system in
          Tab(value: HomeTab.system(system)) {
            page(system)
          } label: {
            Label { Text(system.tabTitle) } icon: { Image(uiImage: SystemIcon.tabImage(system)) }
          }
        }
        ForEach(HomeTab.actions(for: router.system), id: \.self) { tab in
          Tab(tab.title, systemImage: tab.symbol, value: tab) { Color.clear }
        }
      }
      .tint(router.system == .wii ? HomeTheme.of(.wii).ink : HomeTheme.of(router.system).prominent)
      // the GameCube shelf is dark in both modes; the bar has to match it to stay readable
      .environment(\.colorScheme, router.system == .gameCube ? .dark : colorScheme)
      .scaleEffect(router.curtain && !reduceMotion ? 1.06 : 1)
      Color.black
        .ignoresSafeArea()
        .opacity(router.curtain ? 1 : 0)
        .allowsHitTesting(router.curtain)
    }
    .toolbar(.hidden, for: .navigationBar)
    .onAppear {
      router.homeCovered = false
      router.lift()
    }
    .onDisappear { router.homeCovered = true }
  }

  @ViewBuilder private func page(_ system: HomeSystem) -> some View {
    ZStack(alignment: .top) {
      stage(system)
      shelf(system)
      HomeHeader(system: system, u: u)
    }
  }

  @ViewBuilder private func shelf(_ system: HomeSystem) -> some View {
    switch system {
    case .gameCube: gameCube()
    case .wii: wii()
    case .wiiU: wiiU()
    #if canImport(IridiaCtrCore)
    case .ctr: CtrHomeView()
    #endif
    }
  }

  @ViewBuilder private func stage(_ system: HomeSystem) -> some View {
    switch system {
    case .gameCube: IridiaGlass.stage
    case .wii: WiiTheme.stage
    case .wiiU:
      #if canImport(IridiaCafeCore)
      WiiUTheme.stage
      #endif
    #if canImport(IridiaCtrCore)
    case .ctr: CtrTheme.stage
    #endif
    }
  }
}

enum HomeTab: Hashable {
  case system(HomeSystem)
  case action(HomeAction)

  static func actions(for system: HomeSystem) -> [HomeTab] {
    #if canImport(IridiaCtrCore)
    if system == .ctr { return [.action(.controllers), .action(.help)] }
    #endif
    return system == .wiiU ? [.action(.controllers), .action(.help)] : [.action(.saves), .action(.controllers)]
  }

  var title: String {
    switch self {
    case .system(let system): return system.tabTitle
    case .action(.saves): return L("Saves")
    case .action(.help): return L("Help")
    default: return L("Controllers")
    }
  }

  var symbol: String {
    switch self {
    case .action(.saves): return "square.stack.3d.up"
    case .action(.help): return "questionmark.circle"
    default: return "gamecontroller"
    }
  }
}

extension HomeSystem {
  var tabTitle: String {
    switch self {
    case .gameCube: return L("GameCube")
    case .wii: return L("Wii")
    case .wiiU: return L("Wii U")
    #if canImport(IridiaCtrCore)
    case .ctr: return CL("3DS")
    #endif
    }
  }
}

private struct HomeHeader: View {
  let system: HomeSystem
  let u: CGFloat

  @ObservedObject private var router = HomeRouter.shared
  @ObservedObject private var store = IridiaUnlock.store
  @AppStorage("downloadsFolderName") private var downloadsName: String?
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Namespace private var glass
  @State private var headerWidth: CGFloat = 0

  private var theme: HomeTheme { .of(system) }

  var body: some View { header }

  private var title: String {
    switch system {
    case .gameCube: return "Iridia"
    case .wii: return L("Wii")
    case .wiiU: return L("Wii U (Experimental)")
    #if canImport(IridiaCtrCore)
    case .ctr: return CL("3DS (Experimental)")
    #endif
    }
  }

  private var canAddGames: Bool {
    #if canImport(IridiaCafeCore)
    if system == .wiiU { return WiiUModel.canRunGames }
    #endif
    return true
  }

  private var header: some View {
    // Slide Over and narrow split views: a smaller mark. Whenever the title wouldn't fit beside a worded
    // Unlock button, the button shows only its icon.
    let narrow = headerWidth > 0 && headerWidth < 360
    let compactUnlock = narrow || (headerWidth > 0 && !fullHeaderFits)
    return HStack(spacing: 8 * u) {
      ZStack {
        IridiaCube.mark.resizable().scaledToFit().opacity(system == .gameCube ? 1 : 0)
        WiiMark(size: 38 * u).opacity(system == .wii ? 1 : 0)
        #if canImport(IridiaCafeCore)
        WiiUMark(size: 38 * u).opacity(system == .wiiU ? 1 : 0)
        #endif
      }
      .frame(width: (narrow ? 30 : 40) * u, height: (narrow ? 30 : 40) * u)
      .accessibilityHidden(true)
      ViewThatFits(in: .horizontal) {
        titleLine(title, size: system == .wiiU ? 22 : 24)
          .fixedSize()
        // "Wii U" over "(Experimental)", each line shrinking on its own, rather than one cut off line.
        VStack(alignment: .leading, spacing: 0) {
          ForEach(Array(titleLines.enumerated()), id: \.offset) { index, line in
            titleLine(line, size: index == 0 ? 22 : 15)
              .minimumScaleFactor(0.5)
          }
        }
      }
      .foregroundStyle(theme.ink)
      .contentTransition(.opacity)
      .layoutPriority(1)
      Spacer(minLength: 4)
      GlassEffectContainer(spacing: 8 * u) {
        HStack(spacing: 8 * u) {
          if !IridiaUnlock.isUnlocked {
            Button { router.send(.unlock) } label: {
              Group {
                if compactUnlock {
                  Image(systemName: "lock.open.fill")
                } else {
                  Text(L("Unlock"))
                }
              }
                .font(.system(size: 14 * u, weight: .bold))
                .foregroundStyle(theme.onProminent)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, (compactUnlock ? 11 : 14) * u)
                .frame(height: 36 * u)
                .homeGlass(theme.prominent.opacity(0.9), solid: theme.prominent, in: Capsule(), reduce: reduceTransparency)
                .glassEffectID("unlock", in: glass)
            }
            .buttonStyle(SpringPressStyle())
            .accessibilityLabel(L("Unlock Full Version"))
          }
          if canAddGames {
            Menu { addMenu } label: { circleIcon("plus", id: "add") }
              .accessibilityLabel(L("Add a game"))
          }
          Button { router.send(.settings) } label: { circleIcon("slider.horizontal.3", id: "settings") }
            .buttonStyle(SpringPressStyle())
            .accessibilityLabel(L("Settings"))
        }
      }
    }
    .padding(.horizontal, (narrow ? 14 : 20) * u)
    .padding(.top, 8 * u)
    .frame(height: HomeMetrics.headerHeight(u), alignment: .bottom)
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { headerWidth = $0 }
  }

  /// The header at full size, title on at most two unshrunk lines, fits the width.
  private var fullHeaderFits: Bool {
    func width(_ text: String, _ size: CGFloat, _ weight: UIFont.Weight) -> CGFloat {
      (text as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: size * u, weight: weight)]).width
    }
    let lines = titleLines
    let titleWidth = lines.count > 1
      ? max(width(lines[0], 22, .semibold), width(lines[1], 15, .semibold))
      : width(title, system == .wiiU ? 22 : 24, .semibold)
    var buttons = 44 * u + (canAddGames ? 52 * u : 0)
    if !IridiaUnlock.isUnlocked { buttons += width(L("Unlock"), 14, .bold) + 28 * u + 8 * u }
    let fixed = 40 * u + 2 * 20 * u + 8 * u + 4 + 8 * u
    return fixed + titleWidth + buttons <= headerWidth
  }

  private func titleLine(_ text: String, size: CGFloat) -> some View {
    Text(text)
      .font(.system(size: size * u, weight: .semibold))
      .lineLimit(1)
  }

  /// The title split before its bracket ("Wii U" and "(Experimental)"); a title without one stays whole.
  private var titleLines: [String] {
    guard let cut = title.firstIndex(where: { $0 == "(" || $0 == "（" }), cut != title.startIndex else { return [title] }
    return [String(title[..<cut]).trimmingCharacters(in: .whitespaces), String(title[cut...])]
  }

  private func circleIcon(_ symbol: String, id: String) -> some View {
    Image(systemName: symbol)
      .font(.system(size: 17 * u, weight: .semibold))
      .foregroundStyle(theme.icon)
      .frame(width: 44 * u, height: 44 * u)
      .homeGlass(theme.glassTint, solid: theme.solid, in: Circle(), reduce: reduceTransparency)
      .glassEffectID(id, in: glass)
  }

  @ViewBuilder private var addMenu: some View {
    Button { router.send(.chooseFile) } label: { Label(L("Choose a Game File"), systemImage: "doc.badge.plus") }
    Button { router.send(.filesGuide) } label: { Label(L("Add with the Files App"), systemImage: "folder") }
    if let name = downloadsName {
      Button { router.send(.checkDownloads) } label: {
        Label(String(format: L("Check %@ Now"), name), systemImage: "arrow.down.circle")
      }
      if system != .wiiU {
        Button { router.send(.stopDownloads) } label: {
          Label(String(format: L("Stop Checking %@"), name), systemImage: "xmark.circle")
        }
      }
    } else {
      Button { router.send(.chooseDownloads) } label: {
        Label(L("Check Downloads for Games"), systemImage: "arrow.down.circle")
      }
    }
  }
}

extension View {
  /// Liquid Glass, or a plain fill when Reduce Transparency is on.
  @ViewBuilder func homeGlass<S: Shape>(_ tint: Color, solid: Color, in shape: S, reduce: Bool) -> some View {
    if reduce {
      background(shape.fill(solid))
    } else {
      glassEffect(.regular.tint(tint).interactive(), in: shape)
    }
  }
}
#endif
