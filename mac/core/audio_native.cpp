#include "audio_native.h"

#include <AudioToolbox/AudioToolbox.h>
#include <cstring>
#include <fcntl.h>
#include <unistd.h>

namespace {
class CoreAudioPlayer final : public NativePlayer {
public:
    explicit CoreAudioPlayer(int fd) : fd_(fd) { fcntl(fd_, F_SETFL, fcntl(fd_, F_GETFL) | O_NONBLOCK); }
    ~CoreAudioPlayer() override {
        if (unit_) {
            AudioOutputUnitStop(unit_);
            AudioUnitUninitialize(unit_);
            AudioComponentInstanceDispose(unit_);
        }
        ::close(fd_);  // a write waiting for room ends here
    }

    bool start() {
        const AudioComponentDescription d{kAudioUnitType_Output, kAudioUnitSubType_DefaultOutput, kAudioUnitManufacturer_Apple, 0, 0};
        AudioComponent c = AudioComponentFindNext(nullptr, &d);
        if (!c || AudioComponentInstanceNew(c, &unit_)) return false;
        AudioStreamBasicDescription f{};
        f.mSampleRate = 48000;
        f.mFormatID = kAudioFormatLinearPCM;
        f.mFormatFlags = kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked;
        f.mChannelsPerFrame = 2;
        f.mBitsPerChannel = 16;
        f.mFramesPerPacket = 1;
        f.mBytesPerFrame = f.mBytesPerPacket = 4;
        const AURenderCallbackStruct cb{render, this};
        return !AudioUnitSetProperty(unit_, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &f, sizeof f) &&
               !AudioUnitSetProperty(unit_, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &cb, sizeof cb) && !AudioUnitInitialize(unit_) && !AudioOutputUnitStart(unit_);
    }

private:
    static OSStatus render(void* self, AudioUnitRenderActionFlags* flags, const AudioTimeStamp*, UInt32, UInt32, AudioBufferList* out) {
        auto* p = static_cast<CoreAudioPlayer*>(self);
        char* to = static_cast<char*>(out->mBuffers[0].mData);
        size_t want = out->mBuffers[0].mDataByteSize, have = 0;
        while (have < want) {
            const ssize_t n = ::read(p->fd_, to + have, want - have);
            if (n <= 0) break;
            have += static_cast<size_t>(n);
        }
        // The other side keeps the pipe from running dry; this is for the very start.
        std::memset(to + have, 0, want - have);
        if (!have) *flags |= kAudioUnitRenderAction_OutputIsSilence;
        return noErr;
    }
    int fd_;
    AudioUnit unit_{nullptr};
};
}  // namespace

std::unique_ptr<NativePlayer> play_with_core_audio(int fd) {
    auto p = std::make_unique<CoreAudioPlayer>(fd);
    if (!p->start()) return nullptr;
    return p;
}
