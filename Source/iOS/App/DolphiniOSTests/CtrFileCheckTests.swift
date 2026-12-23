// SPDX-License-Identifier: GPL-2.0-or-later

#if canImport(IridiaCtrCore)
import XCTest
@testable import Iridia

final class CtrFileCheckTests: XCTestCase {
  private func header(_ build: (inout [UInt8]) -> Void) -> Data {
    var h = [UInt8](repeating: 0, count: 0x200)
    build(&h)
    return Data(h)
  }

  private func put(_ value: UInt32, at offset: Int, in h: inout [UInt8]) {
    for i in 0..<4 { h[offset + i] = UInt8((value >> (8 * UInt32(i))) & 0xFF) }
  }

  private func put16(_ value: UInt16, at offset: Int, in h: inout [UInt8]) {
    h[offset] = UInt8(value & 0xFF)
    h[offset + 1] = UInt8(value >> 8)
  }

  private func ncsd(units: UInt32, magic: String = "NCSD") -> Data {
    header { h in
      h.replaceSubrange(0x100..<0x104, with: Array(magic.utf8))
      put(units, at: 0x104, in: &h)
    }
  }

  func testCardDumpCutShortIsFound() {
    let h = ncsd(units: 0x100000)
    XCTAssertTrue(CtrFileCheck.isCut(header: h, fileSize: 1 << 20))
    XCTAssertFalse(CtrFileCheck.isCut(header: h, fileSize: 512 << 20))
    XCTAssertFalse(CtrFileCheck.isCut(header: h, fileSize: (512 << 20) + 4096), "trailing bytes are fine")
  }

  func testTrimmedCardDumpIsNotCut() {
    let h = header { h in
      h.replaceSubrange(0x100..<0x104, with: Array("NCSD".utf8))
      put(0x40_0000, at: 0x104, in: &h)  // a 2 GB card
      put(0x4000, at: 0x120, in: &h)     // game partition at 8 MB, 300 MB long
      put(0x9_6000, at: 0x124, in: &h)
      put(0x9_A000, at: 0x128, in: &h)   // manual partition right after it, 1 MB long
      put(0x800, at: 0x12C, in: &h)
    }
    let end: UInt64 = (0x9_A000 + 0x800) * 0x200
    XCTAssertFalse(CtrFileCheck.isCut(header: h, fileSize: end), "a trimmed dump ends where its last partition does")
    XCTAssertTrue(CtrFileCheck.isCut(header: h, fileSize: end - 0x200))
  }

  func testProgramCutShortIsFound() {
    let h = ncsd(units: 0x800, magic: "NCCH")
    XCTAssertTrue(CtrFileCheck.isCut(header: h, fileSize: 0x800 * 0x200 - 1))
    XCTAssertFalse(CtrFileCheck.isCut(header: h, fileSize: 0x800 * 0x200))
  }

  func testPrototypeProgramSizedInBytesIsNotCut() {
    let h = ncsd(units: 0x9000, magic: "NCCH")
    XCTAssertFalse(CtrFileCheck.isCut(header: h, fileSize: 0x9000))
  }

  func testHomebrewCutShortIsFound() {
    let h = header { h in
      h.replaceSubrange(0..<4, with: Array("3DSX".utf8))
      put16(0x2C, at: 4, in: &h)
      put16(8, at: 6, in: &h)
      put(0x1000, at: 0x10, in: &h)
      put(0x200, at: 0x14, in: &h)
      put(0x300, at: 0x18, in: &h)
      put(0x100, at: 0x1C, in: &h)
      put(0x2000, at: 0x20, in: &h)
      put(0x36C0, at: 0x24, in: &h)
      put(0x56C0, at: 0x28, in: &h)
    }
    XCTAssertEqual(CtrFileCheck.expectedSize(header: h), 0x56C0)
    XCTAssertTrue(CtrFileCheck.isCut(header: h, fileSize: 0x1000))
    XCTAssertFalse(CtrFileCheck.isCut(header: h, fileSize: 0x56C0))
  }

  func testOtherFilesAreLeftToTheCore() {
    XCTAssertNil(CtrFileCheck.expectedSize(header: Data(repeating: 0, count: 0x200)))
    XCTAssertNil(CtrFileCheck.expectedSize(header: Data("3DSX".utf8)))
    XCTAssertFalse(CtrFileCheck.isCut(header: Data(), fileSize: 0))
  }

  private func reader(_ file: [UInt8]) -> (UInt64, Int) -> Data {
    { offset, count in
      let start = Int(min(offset, UInt64(file.count)))
      return Data(file[start..<min(file.count, start + count)])
    }
  }

  /// A homebrew program with one 0x1000-byte file in its RomFS; the whole thing is 0x1180 bytes.
  private func homebrewWithRomFS(romfsHeaderSize: UInt32 = 0x28) -> [UInt8] {
    var f = [UInt8](repeating: 0, count: 0x1180)
    f.replaceSubrange(0..<4, with: Array("3DSX".utf8))
    put16(0x2C, at: 4, in: &f)
    put(0x40, at: 0x10, in: &f)
    put(0x100, at: 0x28, in: &f)
    let romfs = 0x100
    for (i, v) in [romfsHeaderSize, 0x28, 4, 0x2C, 0x18, 0x44, 4, 0x48, 0x28, 0x70].enumerated() {
      put(v, at: romfs + i * 4, in: &f)
    }
    let entry = romfs + 0x48
    put(0xFFFF_FFFF, at: entry + 4, in: &f)
    put(0x10, at: entry + 8, in: &f)
    put(0x1000, at: entry + 0x10, in: &f)
    put(0xFFFF_FFFF, at: entry + 0x18, in: &f)
    put(8, at: entry + 0x1C, in: &f)
    return f
  }

  func testHomebrewRomFSCutShortIsFound() {
    let f = homebrewWithRomFS()
    XCTAssertEqual(CtrFileCheck.romfsEnd(header: Data(f.prefix(0x200)), read: reader(f)), 0x1180)
    XCTAssertFalse(CtrFileCheck.isCut(fileSize: 0x1180, read: reader(f)))
    let cut = Array(f.prefix(0x1100))
    XCTAssertFalse(CtrFileCheck.isCut(header: Data(cut.prefix(0x200)), fileSize: 0x1100), "the 3DSX header alone can't tell")
    XCTAssertTrue(CtrFileCheck.isCut(fileSize: 0x1100, read: reader(cut)))
    let noRomFS = Array(f.prefix(0x100))
    XCTAssertTrue(CtrFileCheck.isCut(fileSize: 0x100, read: reader(noRomFS)))
  }

  func testHomebrewWithoutRomFSOrUnknownRomFSIsNotJudged() {
    var f = homebrewWithRomFS()
    put(0, at: 0x28, in: &f)
    XCTAssertNil(CtrFileCheck.romfsEnd(header: Data(f.prefix(0x200)), read: reader(f)))
    let odd = homebrewWithRomFS(romfsHeaderSize: 0x1000)
    XCTAssertNil(CtrFileCheck.romfsEnd(header: Data(odd.prefix(0x200)), read: reader(odd)))
    XCTAssertFalse(CtrFileCheck.isCut(fileSize: 0x1100, read: reader(Array(odd.prefix(0x1100)))))
  }

  private func program(encrypted: Bool) -> [UInt8] {
    var h = [UInt8](repeating: 0, count: 0x200)
    h.replaceSubrange(0x100..<0x104, with: Array("NCCH".utf8))
    put(0x10, at: 0x104, in: &h)
    h[0x18F] = encrypted ? 0x00 : 0x04
    return h
  }

  func testEncryptedProgramIsFound() {
    XCTAssertTrue(CtrFileCheck.isEncrypted(read: reader(program(encrypted: true))))
    XCTAssertFalse(CtrFileCheck.isEncrypted(read: reader(program(encrypted: false))))
  }

  func testEncryptedCardDumpIsFound() {
    for encrypted in [true, false] {
      var f = [UInt8](ncsd(units: 0x40))
      put(0x20, at: 0x120, in: &f)
      f += [UInt8](repeating: 0, count: 0x4000 - f.count) + program(encrypted: encrypted)
      XCTAssertEqual(CtrFileCheck.isEncrypted(read: reader(f)), encrypted)
    }
  }

  func testOtherFilesAreNotCalledEncrypted() {
    XCTAssertFalse(CtrFileCheck.isEncrypted(read: reader(homebrewWithRomFS())))
    XCTAssertFalse(CtrFileCheck.isEncrypted(read: reader([])))
    var f = [UInt8](ncsd(units: 0x40))
    put(0x20, at: 0x120, in: &f)
    XCTAssertFalse(CtrFileCheck.isEncrypted(read: reader(f)), "a card dump cut before its first program is left to the size check")
  }

  func testCutFileOnDisk() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("cut-\(UUID().uuidString).cci")
    defer { try? FileManager.default.removeItem(at: url) }
    try ncsd(units: 0x1000).write(to: url)
    XCTAssertTrue(CtrFileCheck.isCut(url))
    let handle = try FileHandle(forWritingTo: url)
    try handle.truncate(atOffset: 0x1000 * 0x200)
    try handle.close()
    XCTAssertFalse(CtrFileCheck.isCut(url))
  }
}
#endif
