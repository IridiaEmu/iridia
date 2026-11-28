import Foundation

/// Settings that 1.2 and earlier saved under the old fork's names.
enum LegacyDefaults {
  static let renamedKeys: [(old: String, new: String)] = [
    ("icube_vertex_loader_mode", "iridia_vertex_loader_mode"),
    ("icube.cirProfile", "iridia.cirProfile"),
    ("icube.perfSnapshots", "iridia.perfSnapshots"),
    ("icube_pause_menu_volume_before_mute", "iridia_pause_menu_volume_before_mute"),
    ("icube.cloudSync.enabled", "iridia.cloudSync.enabled"),
    ("icube.cloudSync.deviceIdentifier", "iridia.cloudSync.deviceIdentifier"),
    ("ICubeBenchServerEnabled", "IridiaBenchServerEnabled"),
    ("ICubeBenchServerToken", "IridiaBenchServerToken"),
    ("ICubeBenchAllowedClients", "IridiaBenchAllowedClients"),
  ]

  static let keychainService = "iCubeRemoteSource"

  static func migrate(_ defaults: UserDefaults) {
    for (old, new) in renamedKeys {
      guard let value = defaults.object(forKey: old) else { continue }
      if defaults.object(forKey: new) == nil {
        defaults.set(value, forKey: new)
      }
      defaults.removeObject(forKey: old)
    }
  }
}
