// SPDX-License-Identifier: GPL-2.0-or-later

#if os(iOS) && canImport(IridiaCtrCore)
import Foundation

/// Finds 3DS files the core can't play before they reach the shelf: copies that end before their own header says
/// they should (the core would list them and only fail, or crash, once the game reads past the end), and encrypted
/// games (the core plays decrypted ones only).
enum CtrFileCheck {
  private static let mediaUnit: UInt64 = 0x200
  /// More file entries than any real RomFS holds; past this the table is taken as garbage, not as a cut file.
  private static let maxFileTable: UInt64 = 16 << 20

  private struct Bytes {
    let b: [UInt8]
    init(_ data: Data) { b = [UInt8](data) }
    var count: Int { b.count }
    func u16(_ at: Int) -> UInt64 { at >= 0 && at + 2 <= b.count ? UInt64(b[at]) | UInt64(b[at + 1]) << 8 : 0 }
    func u32(_ at: Int) -> UInt64 { u16(at) | u16(at + 2) << 16 }
    func u64(_ at: Int) -> UInt64 { u32(at) | u32(at + 4) << 32 }
    func magic(_ at: Int, _ s: String) -> Bool { at + 4 <= b.count && Array(b[at..<at + 4]) == Array(s.utf8) }
  }

  static func isCut(_ url: URL) -> Bool {
    guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
    defer { try? handle.close() }
    guard let size = try? handle.seekToEnd() else { return false }
    return isCut(fileSize: size, read: reader(handle))
  }

  static func isEncrypted(_ url: URL) -> Bool {
    guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
    defer { try? handle.close() }
    return isEncrypted(read: reader(handle))
  }

  private static func reader(_ handle: FileHandle) -> (UInt64, Int) -> Data {
    { offset, count in
      guard (try? handle.seek(toOffset: offset)) != nil else { return Data() }
      return (try? handle.read(upToCount: count)) ?? Data()
    }
  }

  /// `read(offset, count)` returns up to `count` bytes from `offset`, fewer at the end of the file.
  static func isCut(fileSize: UInt64, read: (UInt64, Int) -> Data) -> Bool {
    let header = read(0, 0x200)
    if isCut(header: header, fileSize: fileSize) { return true }
    if let needed = romfsEnd(header: header, read: read) { return fileSize < needed }
    return false
  }

  static func isCut(header: Data, fileSize: UInt64) -> Bool {
    guard let needed = expectedSize(header: header) else { return false }
    // Prototype programs give their size in bytes, not in media units.
    if needed / mediaUnit == fileSize, Bytes(header).magic(0x100, "NCCH") { return false }
    return fileSize < needed
  }

  /// The smallest size the header allows, or nil when the format isn't one checked here.
  static func expectedSize(header: Data) -> UInt64? {
    let h = Bytes(header)
    if h.magic(0x100, "NCSD") {
      // Trimmed dumps drop the card's unused space but keep the card's size in the header, so the size that counts
      // is where the last partition ends.
      var end: UInt64 = 0
      for entry in stride(from: 0x120, to: 0x160, by: 8) { end = max(end, h.u32(entry) + h.u32(entry + 4)) }
      let units = end > 0 ? end : h.u32(0x104)
      guard units > 0 else { return nil }
      return units * mediaUnit
    }
    if h.magic(0x100, "NCCH") {
      let units = h.u32(0x104)
      guard units > 0 else { return nil }
      return units * mediaUnit
    }
    if h.magic(0, "3DSX") {
      let headerSize = h.u16(4), relocHeaderSize = h.u16(6)
      let code = h.u32(0x10), rodata = h.u32(0x14), data = h.u32(0x18), bss = h.u32(0x1C)
      guard headerSize >= 0x20, data >= bss else { return nil }
      var needed = headerSize + relocHeaderSize * 3 + code + rodata + data - bss
      if headerSize >= 0x2C {
        let smdhOffset = h.u32(0x20), smdhSize = h.u32(0x24), romfsOffset = h.u32(0x28)
        needed = max(needed, smdhOffset + smdhSize, romfsOffset)
      }
      return needed
    }
    return nil
  }

  /// Where a homebrew program's RomFS ends: the 3DSX header has no RomFS size, but the RomFS has its own header
  /// and file table, and the last file's data marks its end. Nil when there's no RomFS or it can't be judged.
  static func romfsEnd(header: Data, read: (UInt64, Int) -> Data) -> UInt64? {
    let h = Bytes(header)
    guard h.magic(0, "3DSX"), h.u16(4) >= 0x2C else { return nil }
    let base = h.u32(0x28)
    guard base > 0 else { return nil }
    let r = Bytes(read(base, 0x28))
    guard r.count == 0x28 else { return base + 0x28 }
    guard r.u32(0) == 0x28 else { return nil }
    var metaEnd: UInt64 = 0x28
    for table in stride(from: 4, to: 0x24, by: 8) { metaEnd = max(metaEnd, r.u32(table) + r.u32(table + 4)) }
    let tableOffset = r.u32(0x1C), tableSize = r.u32(0x20), dataOffset = r.u32(0x24)
    guard tableSize <= maxFileTable else { return nil }
    let files = Bytes(read(base + tableOffset, Int(tableSize)))
    guard files.count == Int(tableSize) else { return base + tableOffset + tableSize }
    var dataEnd: UInt64 = 0
    var at = 0
    while at + 0x20 <= files.count {
      let offset = files.u64(at + 8), size = files.u64(at + 0x10), nameLength = files.u32(at + 0x1C)
      guard offset < 1 << 40, size < 1 << 40, nameLength <= 0x1000 else { return nil }
      if size > 0 { dataEnd = max(dataEnd, offset + size) }
      at += 0x20 + Int((nameLength + 3) & ~3)
    }
    return base + max(metaEnd, dataOffset + dataEnd)
  }

  /// A game card dump or program whose contents are still encrypted. Compressed forms (.zcci and the like) are
  /// left to the core, which says so when the game is opened.
  static func isEncrypted(read: (UInt64, Int) -> Data) -> Bool {
    let header = Bytes(read(0, 0x200))
    if header.magic(0x100, "NCSD") {
      let firstPartition = header.u32(0x120) * mediaUnit
      guard firstPartition > 0 else { return false }
      return isEncrypted(program: read(firstPartition, 0x200))
    }
    return isEncrypted(program: Data(header.b))
  }

  static func isEncrypted(program header: Data) -> Bool {
    let h = Bytes(header)
    guard h.magic(0x100, "NCCH"), h.count >= 0x190 else { return false }
    let noCrypto: UInt8 = 0x04
    return h.b[0x18F] & noCrypto == 0
  }
}
#endif
