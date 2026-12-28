// Loads the built driver bundle the way coreaudiod does, with a stand-in host,
// and drives its I/O entry points. Needs no install and no extra rights.
#include <CoreAudio/AudioServerPlugIn.h>
#include <CoreFoundation/CoreFoundation.h>

#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

namespace {

int failures = 0;

void Expect(bool ok, const char* what)
{
    std::printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    failures += ok ? 0 : 1;
}

OSStatus PropertiesChanged(AudioServerPlugInHostRef, AudioObjectID, UInt32, const AudioObjectPropertyAddress*) { return 0; }
OSStatus CopyFromStorage(AudioServerPlugInHostRef, CFStringRef, CFPropertyListRef* out) { *out = nullptr; return 0; }
OSStatus WriteToStorage(AudioServerPlugInHostRef, CFStringRef, CFPropertyListRef) { return 0; }
OSStatus DeleteFromStorage(AudioServerPlugInHostRef, CFStringRef) { return 0; }
OSStatus RequestConfigurationChange(AudioServerPlugInHostRef, AudioObjectID, UInt64, void*) { return 0; }

const AudioServerPlugInHostInterface host = {
    PropertiesChanged, CopyFromStorage, WriteToStorage, DeleteFromStorage, RequestConfigurationChange};

AudioServerPlugInDriverRef driver = nullptr;

template <class T>
std::vector<T> Get(AudioObjectID object, AudioObjectPropertySelector selector,
    AudioObjectPropertyScope scope = kAudioObjectPropertyScopeGlobal)
{
    const AudioObjectPropertyAddress address = {selector, scope, kAudioObjectPropertyElementMain};
    UInt32 size = 0;
    if ((*driver)->GetPropertyDataSize(driver, object, 0, &address, 0, nullptr, &size) != 0) {
        return {};
    }
    std::vector<T> values(size / sizeof(T));
    if ((*driver)->GetPropertyData(driver, object, 0, &address, 0, nullptr, size, &size, values.data()) != 0) {
        return {};
    }
    values.resize(size / sizeof(T));
    return values;
}

std::string Text(AudioObjectID object, AudioObjectPropertySelector selector)
{
    const auto values = Get<CFStringRef>(object, selector);
    char buffer[256] = {};
    if (values.size() == 1) {
        CFStringGetCString(values[0], buffer, sizeof(buffer), kCFStringEncodingUTF8);
        CFRelease(values[0]);
    }
    return buffer;
}

constexpr UInt32 Frames = 512;

void Cycle(AudioObjectID device, AudioObjectID stream, UInt32 operation, Float64 time, Float32* buffer)
{
    AudioServerPlugInIOCycleInfo info = {};
    info.mInputTime.mSampleTime = time;
    info.mOutputTime.mSampleTime = time;
    Expect((*driver)->DoIOOperation(driver, device, stream, 1, operation, Frames, &info, buffer, nullptr) == 0,
        operation == kAudioServerPlugInIOOperationWriteMix ? "write cycle accepted" : "read cycle accepted");
}

std::vector<Float32> Tone(Float32 offset)
{
    std::vector<Float32> samples(Frames);
    for (UInt32 n = 0; n < Frames; n++) {
        samples[n] = offset + Float32(n) / Float32(Frames * 4);
    }
    return samples;
}

bool Silent(const std::vector<Float32>& samples)
{
    for (auto s : samples) {
        if (s != 0.0f) {
            return false;
        }
    }
    return true;
}

} // namespace

int main(int argc, char** argv)
{
    if (argc != 2) {
        std::fprintf(stderr, "usage: DriverTest <path to SideMic.driver>\n");
        return 2;
    }

    CFURLRef url = CFURLCreateFromFileSystemRepresentation(
        nullptr, reinterpret_cast<const UInt8*>(argv[1]), CFIndex(std::strlen(argv[1])), true);
    CFPlugInRef plugin = CFPlugInCreate(nullptr, url);
    Expect(plugin != nullptr, "bundle loads as a plug-in");
    if (!plugin) {
        return 1;
    }
    CFArrayRef factories = CFPlugInFindFactoriesForPlugInTypeInPlugIn(kAudioServerPlugInTypeUUID, plugin);
    Expect(factories && CFArrayGetCount(factories) == 1, "Info.plist names one audio plug-in factory");
    if (!factories || CFArrayGetCount(factories) != 1) {
        return 1;
    }
    driver = static_cast<AudioServerPlugInDriverRef>(CFPlugInInstanceCreate(
        nullptr, static_cast<CFUUIDRef>(CFArrayGetValueAtIndex(factories, 0)), kAudioServerPlugInTypeUUID));
    Expect(driver != nullptr, "factory returns a driver");
    if (!driver) {
        return 1;
    }
    Expect((*driver)->Initialize(driver, &host) == 0, "driver initialises");

    const auto devices = Get<AudioObjectID>(kAudioObjectPlugInObject, kAudioPlugInPropertyDeviceList);
    Expect(devices.size() == 1, "one device");
    if (devices.size() != 1) {
        return 1;
    }
    const AudioObjectID device = devices[0];
    Expect(Text(device, kAudioDevicePropertyDeviceUID) == "SideMic_UID", "device UID");
    Expect(Text(device, kAudioObjectPropertyName) == SIDEMIC_DEVICE_NAME, "device name");

    const auto inputs = Get<AudioObjectID>(device, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput);
    const auto outputs = Get<AudioObjectID>(device, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput);
    Expect(inputs.size() == 1 && outputs.size() == 1, "one input and one output stream");
    if (inputs.size() != 1 || outputs.size() != 1) {
        return 1;
    }
    for (const auto stream : {inputs[0], outputs[0]}) {
        const auto format = Get<AudioStreamBasicDescription>(stream, kAudioStreamPropertyPhysicalFormat);
        Expect(format.size() == 1 && format[0].mSampleRate == 48000 && format[0].mChannelsPerFrame == 1
                && format[0].mBitsPerChannel == 32 && format[0].mBytesPerFrame == 4
                && (format[0].mFormatFlags & kAudioFormatFlagIsFloat),
            "stream is 48 kHz mono Float32");
    }

    Expect((*driver)->StartIO(driver, device, 1) == 0, "I/O starts");

    auto in = Tone(1);
    Cycle(device, outputs[0], kAudioServerPlugInIOOperationWriteMix, 1000, in.data());
    std::vector<Float32> out(Frames, -1);
    Cycle(device, inputs[0], kAudioServerPlugInIOOperationReadInput, 1000, out.data());
    Expect(out == in, "audio written at a timestamp reads back at that timestamp");

    out.assign(Frames, -1);
    Cycle(device, inputs[0], kAudioServerPlugInIOOperationReadInput, 50000, out.data());
    Expect(Silent(out), "frames never written read as silence");

    out.assign(Frames, -1);
    Cycle(device, inputs[0], kAudioServerPlugInIOOperationReadInput, 1000 + 65536, out.data());
    Expect(Silent(out), "audio is not repeated one ring length later");

    // Around the end of the ring.
    in = Tone(2);
    Cycle(device, outputs[0], kAudioServerPlugInIOOperationWriteMix, 65536 - 100, in.data());
    Cycle(device, inputs[0], kAudioServerPlugInIOOperationReadInput, 65536 - 100, out.data());
    Expect(out == in, "audio survives the ring wrapping");

    // Sample time starts again from zero each time I/O restarts.
    Expect((*driver)->StopIO(driver, device, 1) == 0, "I/O stops");
    Expect((*driver)->StartIO(driver, device, 1) == 0, "I/O starts again");
    out.assign(Frames, -1);
    Cycle(device, inputs[0], kAudioServerPlugInIOOperationReadInput, 1000, out.data());
    Expect(Silent(out), "audio from the last session is not replayed after a restart");
    Expect((*driver)->StopIO(driver, device, 1) == 0, "I/O stops again");

    std::printf("%d failure(s)\n", failures);
    return failures == 0 ? 0 : 1;
}
