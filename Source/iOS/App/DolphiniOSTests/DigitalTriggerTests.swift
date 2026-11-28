// Copyright 2026 DolphiniOS Project
// SPDX-License-Identifier: GPL-2.0-or-later

import XCTest

@testable import Iridia

/// A physical pad's full trigger press must click L or R (Super Mario Sunshine's ground pound reads the L click).
/// Runs on GameCube port 4, which the test host never drives; its device and triggers are put back afterwards.
final class DigitalTriggerTests: XCTestCase {
  private static let port = 4
  private static let triggersGroup = 4
  private static let l = 0, r = 1, lAnalog = 2, rAnalog = 3
  private static let padQualifier = "MFi/0/Gamepad"

  private let service = ControllerAssignmentService(writer: BridgeControllerConfigWriter())
  private var savedDevice = ""
  private var savedTriggers: [String] = []
  private var savedThreshold = 90.0

  override func setUp() {
    super.setUp()
    savedDevice = TVControllerMappingBridge.defaultDevice(forGCPort: Self.port) as String
    savedTriggers = triggers()
    savedThreshold = threshold()
  }

  override func tearDown() {
    for (index, expression) in savedTriggers.enumerated() {
      TVControllerMappingBridge.setPadControlExpressionForPort(
        Self.port, group: Self.triggersGroup, index: index, expression: expression)
    }
    setThreshold(savedThreshold)
    TVControllerMappingBridge.setDefaultDevice(savedDevice, forGCPort: Self.port)
    super.tearDown()
  }

  func test_aNewPad_getsDigitalTriggers() {
    service.assignTouchscreen(toPlayer: Self.port - 1, system: .gamecube)

    service.assign(qualifier: Self.padQualifier, toPlayer: Self.port - 1, system: .gamecube)

    XCTAssertEqual(triggers()[Self.l], "`L Trigger`")
    XCTAssertEqual(triggers()[Self.r], "`R Trigger`")
  }

  func test_aSavedPadMappingWithoutDigitalTriggers_getsThemFromTheAnalogOnes() {
    TVControllerMappingBridge.setDefaultDevice(Self.padQualifier, forGCPort: Self.port)
    set(l: "", r: "", lAnalog: "`L Trigger`", rAnalog: "`R Trigger`")

    XCTAssertTrue(TVControllerMappingBridge.fillTriggerDefaults())

    XCTAssertEqual(triggers()[Self.l], "`L Trigger`")
    XCTAssertEqual(triggers()[Self.r], "`R Trigger`")
  }

  func test_aCustomDigitalTrigger_isKept() {
    TVControllerMappingBridge.setDefaultDevice(Self.padQualifier, forGCPort: Self.port)
    set(l: "`L Shoulder`", r: "", lAnalog: "`L Trigger`", rAnalog: "")

    XCTAssertTrue(TVControllerMappingBridge.fillTriggerDefaults())

    XCTAssertEqual(triggers()[Self.l], "`L Shoulder`")
    XCTAssertEqual(triggers()[Self.r], "", "no analog R to copy")
  }

  func test_theTouchscreen_isLeftAlone() {
    TVControllerMappingBridge.setDefaultDevice("iOS/\(Self.port - 1)/Touchscreen", forGCPort: Self.port)
    set(l: "", r: "", lAnalog: "`Axis 20`", rAnalog: "`Axis 21`")

    XCTAssertTrue(TVControllerMappingBridge.fillTriggerDefaults())

    XCTAssertEqual(triggers()[Self.l], "")
    XCTAssertEqual(triggers()[Self.r], "")
  }

  func test_aPadAtTheOldThreshold_movesTo85_aCustomOneIsKept() {
    TVControllerMappingBridge.setDefaultDevice(Self.padQualifier, forGCPort: Self.port)
    setThreshold(90)
    XCTAssertTrue(TVControllerMappingBridge.fillTriggerDefaults())
    XCTAssertEqual(threshold(), 85, accuracy: 0.001)

    setThreshold(70)
    XCTAssertTrue(TVControllerMappingBridge.fillTriggerDefaults())
    XCTAssertEqual(threshold(), 70, accuracy: 0.001)
  }

  func test_theKeyboard_keepsItsThreshold() {
    TVControllerMappingBridge.setDefaultDevice("MFi/0/Keyboard", forGCPort: Self.port)
    setThreshold(90)
    XCTAssertTrue(TVControllerMappingBridge.fillTriggerDefaults())
    XCTAssertEqual(threshold(), 90, accuracy: 0.001)
  }

  private func triggers() -> [String] {
    (TVControllerMappingBridge.padControlExpressions(forGroup: Self.port, group: Self.triggersGroup) as [String])
      .prefix(4).map { $0 == "—" ? "" : $0 }
  }

  // Literal expressions stand in for a trigger: "0.85" is a trigger that only reaches 85% at a full pull.

  func test_aTriggerReading85Percent_clicksAtTheNewThreshold() {
    setThreshold(85)
    set(l: "0.85", r: "0.84", lAnalog: "0.85", rAnalog: "0.84")
    let state = live()
    XCTAssertTrue(state.lClick)
    XCTAssertEqual(state.l, 1, accuracy: 0.001, "a click is a full analog press")
    XCTAssertFalse(state.rClick)
    XCTAssertEqual(state.r, 0.84, accuracy: 0.001)
  }

  func test_theOldThreshold_missesA85PercentTrigger() {
    setThreshold(90)
    set(l: "0.85", r: "", lAnalog: "0.85", rAnalog: "")
    XCTAssertFalse(live().lClick)
  }

  func test_aDeadZone_isTakenOffBeforeTheThreshold() {
    setThreshold(85)
    setSetting("Dead Zone", 10)
    set(l: "0.85", r: "", lAnalog: "0.85", rAnalog: "")
    XCTAssertFalse(live().lClick, "(0.85 - 0.1) / 0.9 = 0.83")
    setSetting("Dead Zone", 0)
  }

  func test_lightPress_givesADigitalTriggerAPartialPress_andAnotherButtonClicks() {
    setSetting("Light Press", 45)
    set(l: "0", r: "", lAnalog: "1", rAnalog: "")
    var state = live()
    XCTAssertEqual(state.l, 0.45, accuracy: 0.001)
    XCTAssertFalse(state.lClick)

    set(l: "1", r: "", lAnalog: "1", rAnalog: "")
    state = live()
    XCTAssertTrue(state.lClick)
    XCTAssertEqual(state.l, 1, accuracy: 0.001)
    setSetting("Light Press", 0)
  }

  func test_lightPressOff_leavesAnalogTriggersAlone() {
    setSetting("Light Press", 0)
    set(l: "", r: "", lAnalog: "0.3", rAnalog: "")
    XCTAssertEqual(live().l, 0.3, accuracy: 0.001)
  }

  func test_theClassicController_hasNoLightPress() {
    let names = DOLControllerSettingsBridge.numericSettings(owner: .classic, port: 1, group: 1).map(\.coreName)
    XCTAssertFalse(names.contains("Light Press"))
    XCTAssertTrue(DOLControllerSettingsBridge.numericSettings(owner: .gcPad, port: Self.port, group: Self.triggersGroup)
      .contains { $0.coreName == "Light Press" })
  }

  func test_aKeyboard_getsTheKeyboardProfile_withTriggersAndHalfPresses() {
    service.assignTouchscreen(toPlayer: Self.port - 1, system: .gamecube)

    service.assign(qualifier: "MFi/0/Keyboard", toPlayer: Self.port - 1, system: .gamecube)

    XCTAssertEqual(triggers()[Self.l], "`Q`")
    XCTAssertEqual(triggers()[Self.r], "`W`")
    XCTAssertEqual(triggers()[Self.lAnalog], "`Q` | (`One` * 0.45)")
    XCTAssertEqual(triggers()[Self.rAnalog], "`W` | (`Two` * 0.45)")
    let buttons = (TVControllerMappingBridge.padControlExpressions(forGroup: Self.port, group: 0) as [String])
    XCTAssertTrue(buttons.contains("`D`"), "Z is on D")
  }

  func test_onlyAKeyboard_getsTheKeyboardProfile() {
    let writer = BridgeControllerConfigWriter()
    XCTAssertEqual(writer.defaultProfileName(forQualifier: "MFi/0/Keyboard", system: .gamecube), "Keyboard")
    XCTAssertEqual(writer.defaultProfileName(forQualifier: "MFi/0/Keyboard", system: .wii), "Physical Controller")
    XCTAssertEqual(writer.defaultProfileName(forQualifier: "MFi/1/Xbox Wireless Controller", system: .gamecube),
                   "Physical Controller")
  }

  private struct Live { let l: Double, r: Double, lClick: Bool, rClick: Bool }

  private func live() -> Live {
    let s = TVControllerMappingBridge.triggerState(forGCPort: Self.port)
    return Live(l: s[0].doubleValue, r: s[1].doubleValue, lClick: s[2].boolValue, rClick: s[3].boolValue)
  }

  private func setting(_ name: String) -> NumericSettingInfo? {
    DOLControllerSettingsBridge.numericSettings(owner: .gcPad, port: Self.port, group: Self.triggersGroup)
      .first { $0.coreName == name }
  }

  private func setSetting(_ name: String, _ value: Double) {
    guard let index = setting(name)?.index else { return XCTFail("no \(name)") }
    DOLControllerSettingsBridge.setNumericSetting(
      value, index: index, owner: .gcPad, port: Self.port, group: Self.triggersGroup)
  }

  private func threshold() -> Double { setting("Threshold")?.value ?? -1 }

  private func setThreshold(_ value: Double) { setSetting("Threshold", value) }

  private func set(l: String, r: String, lAnalog: String, rAnalog: String) {
    for (index, expression) in [(Self.l, l), (Self.r, r), (Self.lAnalog, lAnalog), (Self.rAnalog, rAnalog)] {
      TVControllerMappingBridge.setPadControlExpressionForPort(
        Self.port, group: Self.triggersGroup, index: index, expression: expression)
    }
  }
}
