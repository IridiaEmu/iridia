// Copyright 2017 Dolphin Emulator Project
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once

#include <string>
#include "InputCommon/ControllerEmu/ControlGroup/ControlGroup.h"
#include "InputCommon/ControllerEmu/Setting/NumericSetting.h"
#include "InputCommon/ControllerInterface/CoreDevice.h"

namespace ControllerEmu
{
class MixedTriggers : public ControlGroup
{
public:
  explicit MixedTriggers(const std::string& name);

  void GetState(u16* digital, const u16* bitmasks, ControlState* analog,
                bool adjusted = true) const;
  void GetState(u16* digital, const u16* bitmasks, ControlState* analog,
                const InputOverrideFunction& override_func, bool adjusted = true) const;

  ControlState GetDeadzone() const;
  ControlState GetThreshold() const;

  size_t GetTriggerCount() const;

  // GameCube only (the Classic Controller has none): a press of a trigger that only reads 0 or 1
  // reaches the game as this strength instead, short of the click.
  void AddLightPressSetting();
  ControlState GetLightPress() const;

private:
  ControlState LightPressed(ControlState analog_value) const;

  bool m_has_light_press = false;
  SettingValue<double> m_light_press_setting;
  SettingValue<double> m_threshold_setting;
  SettingValue<double> m_deadzone_setting;
};
}  // namespace ControllerEmu
