// Copyright 2026 Iridia
// Licensed under GPLv2 or any later version

#pragma once

#include <memory>
#include <string_view>
#include "audio_core/sink.h"

namespace AudioCore {

/// iOS output through a RemoteIO audio unit. The unit converts from the 3DS rate itself.
class IOSSink final : public Sink {
public:
    explicit IOSSink(std::string_view device_id);
    ~IOSSink() override;

    unsigned int GetNativeSampleRate() const override;
    void SetCallback(std::function<void(s16*, std::size_t)> cb) override;

    struct Impl;

private:
    std::unique_ptr<Impl> impl;
};

} // namespace AudioCore
