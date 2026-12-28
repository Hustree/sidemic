// SideMic virtual device: audio played into its output comes out of its input.
#include <aspl/Driver.hpp>
#include <CoreAudio/AudioServerPlugIn.h>

#include <array>
#include <atomic>
#include <cmath>

namespace {

constexpr UInt32 SampleRate = 48000;
constexpr UInt32 ChannelCount = 1;
constexpr SInt64 RingFrames = 1 << 16;

class LoopbackHandler : public aspl::ControlRequestHandler, public aspl::IORequestHandler
{
public:
    // Sample time starts again from zero when I/O restarts, so frames remembered from the last session
    // would look current and be replayed to whoever is recording.
    OSStatus OnStartIO() override
    {
        for (Slot& slot : ring_) {
            slot.frame.store(-1, std::memory_order_relaxed);
        }
        return kAudioHardwareNoError;
    }

    void OnWriteMixedOutput(const std::shared_ptr<aspl::Stream>&, Float64, Float64 timestamp,
        const void* bytes, UInt32 bytesCount) override
    {
        const auto* in = static_cast<const Float32*>(bytes);
        const SInt64 start = std::llround(timestamp);
        const SInt64 frames = bytesCount / sizeof(Float32);
        for (SInt64 n = 0; n < frames; n++) {
            Slot& slot = ring_[(start + n) & (RingFrames - 1)];
            slot.sample.store(in[n], std::memory_order_relaxed);
            slot.frame.store(start + n, std::memory_order_release);
        }
    }

    // Each slot remembers which frame it holds, so old audio is never replayed once the app stops writing.
    void OnReadClientInput(const std::shared_ptr<aspl::Client>&, const std::shared_ptr<aspl::Stream>&,
        Float64, Float64 timestamp, void* bytes, UInt32 bytesCount) override
    {
        auto* out = static_cast<Float32*>(bytes);
        const SInt64 start = std::llround(timestamp);
        const SInt64 frames = bytesCount / sizeof(Float32);
        for (SInt64 n = 0; n < frames; n++) {
            const Slot& slot = ring_[(start + n) & (RingFrames - 1)];
            out[n] = slot.frame.load(std::memory_order_acquire) == start + n
                ? slot.sample.load(std::memory_order_relaxed) : 0.0f;
        }
    }

private:
    struct Slot
    {
        std::atomic<Float32> sample {0};
        std::atomic<SInt64> frame {-1};
    };
    std::array<Slot, RingFrames> ring_;
};

std::shared_ptr<aspl::Driver> CreateDriver()
{
    auto context = std::make_shared<aspl::Context>(
        std::make_shared<aspl::Tracer>(aspl::Tracer::Mode::Noop));

    aspl::DeviceParameters params;
    params.Name = SIDEMIC_DEVICE_NAME;
    params.Manufacturer = "Joshua Bascos";
    params.DeviceUID = "SideMic_UID";
    params.ModelUID = "SideMic_Model";
    params.SampleRate = SampleRate;
    params.ChannelCount = ChannelCount;
    params.CanBeDefaultForSystemSounds = false;
    auto device = std::make_shared<aspl::Device>(context, params);

    aspl::StreamParameters stream;
    stream.Format = {
        .mSampleRate = SampleRate,
        .mFormatID = kAudioFormatLinearPCM,
        .mFormatFlags = kAudioFormatFlagsNativeFloatPacked,
        .mBytesPerPacket = sizeof(Float32),
        .mFramesPerPacket = 1,
        .mBytesPerFrame = sizeof(Float32),
        .mChannelsPerFrame = ChannelCount,
        .mBitsPerChannel = 32,
    };
    stream.Direction = aspl::Direction::Input;
    device->AddStreamAsync(stream);
    stream.Direction = aspl::Direction::Output;
    device->AddStreamAsync(stream);

    auto handler = std::make_shared<LoopbackHandler>();
    device->SetControlHandler(handler);
    device->SetIOHandler(handler);

    auto plugin = std::make_shared<aspl::Plugin>(context);
    plugin->AddDevice(device);
    return std::make_shared<aspl::Driver>(context, plugin);
}

} // namespace

extern "C" void* SideMicEntryPoint(CFAllocatorRef, CFUUIDRef typeUUID)
{
    if (!CFEqual(typeUUID, kAudioServerPlugInTypeUUID)) {
        return nullptr;
    }
    static std::shared_ptr<aspl::Driver> driver = CreateDriver();
    return driver->GetReference();
}
