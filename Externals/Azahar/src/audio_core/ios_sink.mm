// Copyright 2026 Iridia
// Licensed under GPLv2 or any later version

#include <AudioToolbox/AudioToolbox.h>
#include "audio_core/ios_sink.h"
#include "common/logging/log.h"

namespace AudioCore {

struct IOSSink::Impl {
    AudioUnit unit = nullptr;
    std::function<void(s16*, std::size_t)> cb;

    static OSStatus Render(void* ref, AudioUnitRenderActionFlags*, const AudioTimeStamp*, UInt32, UInt32 frames,
                           AudioBufferList* data) {
        auto* impl = static_cast<Impl*>(ref);
        auto* out = static_cast<s16*>(data->mBuffers[0].mData);
        if (impl->cb)
            impl->cb(out, frames);
        else
            std::fill(out, out + frames * 2, s16{0});
        return noErr;
    }
};

IOSSink::IOSSink(std::string_view) : impl(std::make_unique<Impl>()) {
    AudioComponentDescription desc{};
    desc.componentType = kAudioUnitType_Output;
    desc.componentSubType = kAudioUnitSubType_RemoteIO;
    desc.componentManufacturer = kAudioUnitManufacturer_Apple;
    AudioComponent comp = AudioComponentFindNext(nullptr, &desc);
    if (!comp || AudioComponentInstanceNew(comp, &impl->unit) != noErr) {
        LOG_CRITICAL(Audio_Sink, "no RemoteIO unit");
        impl->unit = nullptr;
        return;
    }
    AudioStreamBasicDescription fmt{};
    fmt.mSampleRate = native_sample_rate;
    fmt.mFormatID = kAudioFormatLinearPCM;
    fmt.mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked;
    fmt.mChannelsPerFrame = 2;
    fmt.mBitsPerChannel = 16;
    fmt.mFramesPerPacket = 1;
    fmt.mBytesPerFrame = 4;
    fmt.mBytesPerPacket = 4;
    AudioUnitSetProperty(impl->unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &fmt, sizeof(fmt));
    AURenderCallbackStruct render{&Impl::Render, impl.get()};
    AudioUnitSetProperty(impl->unit, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &render,
                         sizeof(render));
    if (AudioUnitInitialize(impl->unit) != noErr || AudioOutputUnitStart(impl->unit) != noErr)
        LOG_CRITICAL(Audio_Sink, "RemoteIO did not start");
}

IOSSink::~IOSSink() {
    if (impl->unit) {
        AudioOutputUnitStop(impl->unit);
        AudioUnitUninitialize(impl->unit);
        AudioComponentInstanceDispose(impl->unit);
    }
}

unsigned int IOSSink::GetNativeSampleRate() const {
    return native_sample_rate;
}

void IOSSink::SetCallback(std::function<void(s16*, std::size_t)> cb) {
    impl->cb = std::move(cb);
}

} // namespace AudioCore
