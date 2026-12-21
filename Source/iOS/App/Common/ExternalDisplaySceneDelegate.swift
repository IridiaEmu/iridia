// Copyright 2022 DolphiniOS Project
// SPDX-License-Identifier: GPL-2.0-or-later

import SwiftUI
import UIKit

class ExternalDisplaySceneDelegate: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?

  func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
    EmulationCoordinator.shared().isExternalDisplayConnected = true

    if AppConsts.useSwiftUI {
      guard let windowScene = scene as? UIWindowScene else { return }
      let window = UIWindow(windowScene: windowScene)

#if os(tvOS)
      // tvOS has no wired external-display emulation path; show an empty placeholder.
      window.rootViewController = UIHostingController(rootView: Color.black)
#else
      // iOS / Mac Catalyst: instantiate the real external-display emulation VC from its storyboard.
      // The SwiftUI app-shell graft sets the scene config's storyboard to nil (AppDelegate), so the
      // storyboard no longer auto-loads — we load it explicitly here. Loading it wires the
      // rendererView/waitView IBOutlets and runs viewDidLoad, which calls
      // registerExternalDisplayView:, re-parenting the shared Metal render host onto the external
      // screen. Without this the external window stayed a black placeholder. Falls back to black if
      // the storyboard can't be loaded so a connect never crashes.
      let storyboard = UIStoryboard(name: "ExternalDisplay", bundle: nil)
      if let externalVC = storyboard.instantiateInitialViewController() {
        window.rootViewController = externalVC
        addWiiUOverlay(to: externalVC)
      } else {
        window.rootViewController = UIHostingController(rootView: Color.black)
      }
#endif

      if let tint = UIColor(named: "DolphinTint") {
        window.tintColor = tint
      }
      self.window = window
      window.makeKeyAndVisible()

#if !os(tvOS)
      // UIKit may ignore overscanCompensation if set before the external window is on-screen.
      DispatchQueue.main.async {
        TVEmulationBridge.setOverscanFullscreenEnabled(TVEmulationBridge.overscanFullscreenEnabled())
      }
#endif
    }
  }

  func sceneDidDisconnect(_ scene: UIScene) {
    EmulationCoordinator.shared().isExternalDisplayConnected = false
#if os(iOS)
#if canImport(IridiaCafeCore)
    if let window { SecondScreenHost.release(in: window) }
#endif
    ExternalScreen.shared.setConnected(false)
    window?.rootViewController = nil
    window = nil
#endif
  }

#if os(iOS)
  /// Wii U draws through its own layer, laid over the GameCube and Wii view.
  private func addWiiUOverlay(to parent: UIViewController) {
#if canImport(IridiaCafeCore)
    let host = UIHostingController(rootView: WiiUExternalScreenView())
    host.view.backgroundColor = .clear
    host.view.frame = parent.view.bounds
    host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    parent.addChild(host)
    parent.view.addSubview(host.view)
    host.didMove(toParent: parent)
#endif
#if canImport(IridiaCtrCore)
    let ctr = UIHostingController(rootView: CtrExternalScreenView())
    ctr.view.backgroundColor = .clear
    ctr.view.frame = parent.view.bounds
    ctr.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    parent.addChild(ctr)
    parent.view.addSubview(ctr.view)
    ctr.didMove(toParent: parent)
#endif
    ExternalScreen.shared.setConnected(true)
  }
#endif

  func sceneDidBecomeActive(_ scene: UIScene) {
    //
  }

  func sceneWillResignActive(_ scene: UIScene) {
    //
  }

  func sceneWillEnterForeground(_ scene: UIScene) {
    //
  }

  func sceneDidEnterBackground(_ scene: UIScene) {
    //
  }
}
