// SPDX-License-Identifier: GPL-2.0-or-later
//
// gc-emu: artwork shared by every console: the player's own picture (from Photos or a file), saved as a PNG,
// and the pieces each shelf uses to offer it. Iridia never downloads box art.

#if os(iOS)
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum ArtworkSource: Equatable { case photos, file }

/// A request to choose a picture for `target`, from Photos or from Files.
struct ArtworkRequest<Target>: Identifiable {
  let id = UUID()
  let target: Target
  let source: ArtworkSource
}

enum GameArtwork {
  /// Saves `data` (any image format iOS reads) at `url` as a PNG, at most 900 px tall.
  @discardableResult
  static func savePNG(_ data: Data, to url: URL) -> Bool {
    guard let image = UIImage(data: data) else { return false }
    return savePNG(image, to: url, maxHeight: 900)
  }

  @discardableResult
  static func savePNG(_ image: UIImage, to url: URL, maxHeight: CGFloat) -> Bool {
    let scale = min(1, maxHeight / max(image.size.height, 1))
    let size = CGSize(width: max(1, (image.size.width * scale).rounded()), height: max(1, (image.size.height * scale).rounded()))
    let format = UIGraphicsImageRendererFormat.default()
    format.scale = 1
    let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
      image.draw(in: CGRect(origin: .zero, size: size))
    }
    guard let png = resized.pngData() else { return false }
    do {
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try png.write(to: url, options: .atomic)
    } catch {
      return false
    }
    return true
  }

  /// Reads a picture the player picked in Files (the file may be outside the app's folders).
  static func readPickedFile(_ url: URL) -> Data? {
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    return try? Data(contentsOf: url)
  }
}

/// Decodes the TGA pictures Wii U and other consoles keep their icons in: uncompressed or run-length encoded,
/// 24 or 32 bits per pixel, either row order.
enum TGAImage {
  static func decode(_ data: Data) -> UIImage? {
    let b = [UInt8](data)
    guard b.count > 18 else { return nil }
    let idLength = Int(b[0]), colorMapType = b[1], type = b[2]
    let width = Int(b[12]) | Int(b[13]) << 8, height = Int(b[14]) | Int(b[15]) << 8
    let bpp = Int(b[16]), descriptor = b[17]
    guard colorMapType == 0, type == 2 || type == 10, bpp == 24 || bpp == 32,
          (1...4096).contains(width), (1...4096).contains(height) else { return nil }
    let px = bpp / 8
    var pos = 18 + idLength
    var rgba = [UInt8](repeating: 0, count: width * height * 4)
    var i = 0
    func put(_ at: Int) {
      rgba[i * 4] = b[at + 2]
      rgba[i * 4 + 1] = b[at + 1]
      rgba[i * 4 + 2] = b[at]
      rgba[i * 4 + 3] = px == 4 ? b[at + 3] : 255
      i += 1
    }
    let total = width * height
    if type == 2 {
      guard b.count >= pos + total * px else { return nil }
      while i < total { put(pos); pos += px }
    } else {
      while i < total {
        guard pos < b.count else { return nil }
        let header = Int(b[pos]); pos += 1
        let count = (header & 0x7F) + 1
        if header & 0x80 != 0 {
          guard pos + px <= b.count else { return nil }
          for _ in 0..<count where i < total { put(pos) }
          pos += px
        } else {
          guard pos + count * px <= b.count else { return nil }
          for _ in 0..<count where i < total { put(pos); pos += px }
        }
      }
    }
    // Rows are stored bottom-up unless bit 5 of the descriptor says top-down.
    if descriptor & 0x20 == 0 {
      let row = width * 4
      var flipped = [UInt8](repeating: 0, count: rgba.count)
      for y in 0..<height {
        flipped.replaceSubrange((height - 1 - y) * row..<(height - y) * row, with: rgba[y * row..<(y + 1) * row])
      }
      rgba = flipped
    }
    guard let provider = CGDataProvider(data: Data(rgba) as CFData),
          let cg = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                           space: CGColorSpaceCreateDeviceRGB(),
                           bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                           provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    else { return nil }
    return UIImage(cgImage: cg)
  }
}

/// Which game an open picker is for. The picker closes (and clears its request) before Photos hands the
/// picture over, so the game is kept here until the picture arrives instead of being read from the request.
struct ArtworkPending<Target> {
  private(set) var target: Target?

  mutating func begin(_ request: ArtworkRequest<Target>?) {
    if let request { target = request.target }
  }

  /// The game the picture is for, once; nil if no picker was opened.
  mutating func take() -> Target? {
    defer { target = nil }
    return target
  }
}

/// Shows the Photos picker or the Files picker for an `ArtworkRequest` and hands the chosen picture's data back.
struct ArtworkPicker<Target>: ViewModifier {
  @Binding var request: ArtworkRequest<Target>?
  let onPick: (Target, Data) -> Void
  @State private var photo: PhotosPickerItem?
  @State private var pending = ArtworkPending<Target>()

  func body(content: Content) -> some View {
    content
      .photosPicker(isPresented: shown(.photos), selection: $photo, matching: .images)
      .fileImporter(isPresented: shown(.file), allowedContentTypes: [.image]) { result in
        let target = pending.take()
        if case .success(let url) = result, let target, let data = GameArtwork.readPickedFile(url) {
          onPick(target, data)
        }
      }
      .onChange(of: request?.id) { _, _ in pending.begin(request) }
      .onChange(of: photo) { _, pick in
        guard let pick else { return }
        let target = pending.take()
        photo = nil
        guard let target else { return }
        Task {
          if let data = try? await pick.loadTransferable(type: Data.self) { onPick(target, data) }
        }
      }
  }

  private func shown(_ source: ArtworkSource) -> Binding<Bool> {
    Binding(get: { request?.source == source }, set: { if !$0, request?.source == source { request = nil } })
  }
}

/// The "..." on a game case: opens the game's menu. The target is larger than the circle, so a near miss opens
/// the menu instead of starting the game.
struct ShelfMoreButton<Items: View>: View {
  let title: String
  var ink: Color = .white
  var scale: CGFloat = 1
  @ViewBuilder let items: () -> Items

  var body: some View {
    Menu(content: items) {
      Image(systemName: "ellipsis")
        .font(.system(size: 15 * scale, weight: .bold))
        .foregroundStyle(ink)
        .frame(width: 32 * scale, height: 32 * scale)
        .glassEffect(.regular.interactive(), in: .circle)
        .frame(width: 50 * scale, height: 50 * scale)
        .contentShape(Rectangle())
    }
    .menuOrder(.fixed)
    .accessibilityLabel(String(format: L("More Options for %@"), title))
  }
}

/// Change Artwork (Photos or Files) and Reset Artwork, shared by every shelf's menus.
struct ArtworkMenuItems: View {
  let hasCustom: Bool
  let choose: (ArtworkSource) -> Void
  let reset: () -> Void

  var body: some View {
    Menu {
      Button { choose(.photos) } label: { Label(L("Choose from Photos"), systemImage: "photo.on.rectangle") }
      Button { choose(.file) } label: { Label(L("Choose from Files"), systemImage: "folder") }
    } label: {
      Label(L("Change Artwork"), systemImage: "photo")
    }
    Button(action: reset) { Label(L("Reset Artwork"), systemImage: "arrow.uturn.backward") }
      .disabled(!hasCustom)
  }
}

extension View {
  func artworkPicker<Target>(_ request: Binding<ArtworkRequest<Target>?>, onPick: @escaping (Target, Data) -> Void) -> some View {
    modifier(ArtworkPicker(request: request, onPick: onPick))
  }
}
#endif
