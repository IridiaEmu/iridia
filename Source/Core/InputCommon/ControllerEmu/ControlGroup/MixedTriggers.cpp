// Copyright 2017 Dolphin Emulator Project
// SPDX-License-Identifier: GPL-2.0-or-later

#include "InputCommon/ControllerEmu/ControlGroup/MixedTriggers.h"

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <string>

#include "Common/Common.h"
#include "Common/CommonTypes.h"

#include "InputCommon/ControllerEmu/Control/Control.h"

namespace ControllerEmu
{
MixedTriggers::MixedTriggers(const std::string& name_)
    : ControlGroup(name_, GroupType::MixedTriggers)
{
  AddDeadzoneSetting(&m_deadzone_setting, 25);

  AddSetting(&m_threshold_setting,
             {_trans("Threshold"),
              // i18n: The percent symbol.
              _trans("%"),
              // i18n: Refers to the "threshold" setting for pressure sensitive gamepad inputs.
              _trans("Input strength required for activation.")},
             90, 1, 100);
}

void MixedTriggers::GetState(u16* const digital, const u16* bitmasks, ControlState* analog,
                             bool adjusted) const
{
  const ControlState threshold = GetThreshold();
  ControlState deadzone = GetDeadzone();

  // Return raw values. (used in UI)
  if (!adjusted)
  {
    deadzone = 0.0;
  }

  const int trigger_count = int(controls.size() / 2);
  for (int i = 0; i != trigger_count; ++i)
  {
    const ControlState button_value = ApplyDeadzone(controls[i]->GetState(), deadzone);
    ControlState analog_value =
        std::min(LightPressed(ApplyDeadzone(controls[trigger_count + i]->GetState(), deadzone)), 1.0);

    // Apply threshold:
    if (button_value >= threshold)
    {
      // Fully activate analog:
      analog_value = 1.0;

      // Activate button:
      *digital |= bitmasks[i];
    }

    analog[i] = analog_value;
  }
}

void MixedTriggers::GetState(u16* digital, const u16* bitmasks, ControlState* analog,
                             const InputOverrideFunction& override_func, bool adjusted) const
{
  if (!override_func)
    return GetState(digital, bitmasks, analog, adjusted);

  const ControlState threshold = GetThreshold();
  ControlState deadzone = GetDeadzone();

  // Return raw values. (used in UI)
  if (!adjusted)
  {
    deadzone = 0.0;
  }

  const int trigger_count = int(controls.size() / 2);
  for (int i = 0; i != trigger_count; ++i)
  {
    bool button_bool = false;
    const ControlState button_value = ApplyDeadzone(controls[i]->GetState(), deadzone);
    ControlState analog_value =
        LightPressed(ApplyDeadzone(controls[trigger_count + i]->GetState(), deadzone));

    // Apply threshold:
    if (button_value >= threshold)
    {
      analog_value = 1.0;
      button_bool = true;
    }

    if (const std::optional<ControlState> button_override =
            override_func(name, controls[i]->name, static_cast<ControlState>(button_bool)))
    {
      button_bool = std::lround(*button_override) > 0;
    }

    if (const std::optional<ControlState> analog_override =
            override_func(name, controls[trigger_count + i]->name, analog_value))
    {
      analog_value = *analog_override;
    }

    if (button_bool)
      *digital |= bitmasks[i];
    analog[i] = std::min(analog_value, 1.0);
  }
}

ControlState MixedTriggers::GetDeadzone() const
{
  return m_deadzone_setting.GetValue() / 100;
}

ControlState MixedTriggers::GetThreshold() const
{
  return m_threshold_setting.GetValue() / 100;
}

void MixedTriggers::AddLightPressSetting()
{
  AddSetting(&m_light_press_setting,
             {_trans("Light Press"),
              // i18n: The percent symbol.
              _trans("%"),
              // i18n: Refers to the "light press" setting of GameCube triggers.
              _trans("For triggers that only click: how far a press goes. 0 is off. Bind L or R "
                     "to another button for the full click.")},
             0, 0, 100);
  m_has_light_press = true;
}

ControlState MixedTriggers::GetLightPress() const
{
  return m_has_light_press ? m_light_press_setting.GetValue() / 100 : 0.0;
}

ControlState MixedTriggers::LightPressed(ControlState analog_value) const
{
  const ControlState light = GetLightPress();
  if (light <= 0.0 || analog_value <= 0.0)
    return analog_value;
  return std::min(analog_value, light);
}

size_t MixedTriggers::GetTriggerCount() const
{
  return controls.size() / 2;
}

}  // namespace ControllerEmu
