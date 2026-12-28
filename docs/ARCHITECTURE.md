# Architecture

This describes `main`. The published Mac installer (tag `v1.0.0`) is older: see [Versions](../README.md#versions).

## Parts

| Part | Code | Job |
|---|---|---|
| iPhone app | [iOS/App](../iOS/App) | Captures the microphone, mutes, sends, pairs |
| MicKit | [MicKit/Sources/MicKit](../MicKit/Sources/MicKit) | Packet format, pairing and Keychain, transport, playout buffer |
| Mac app | [Mac/Sources](../Mac/Sources) | Menu bar app: receives, plays into the virtual device, shows the code |
| Driver | [Driver/Driver.cpp](../Driver/Driver.cpp) | Virtual device whose input is what was played into its output |

## Audio path

1. [AudioCaptureService](../iOS/App/Services/AudioCaptureService.swift) records with `AVAudioSinkNode`. It asks for 48 kHz and a 10 ms buffer, which iOS may not grant, and uses the hardware rate it gets. Bluetooth hands-free input is allowed.
2. The audio thread copies one channel into [SampleRing](../iOS/App/Services/SampleRing.swift).
3. A reader queue, on a 5 ms timer, drains the ring. [SampleBlocker](../iOS/App/Services/SampleBlocker.swift) cuts it into 10 ms blocks of 16-bit mono.
4. `blockHandler` in [MicViewModel](../iOS/App/Features/Mic/MicViewModel.swift) zeros the block when muted and hands it to `MicClient`.
5. `MicServer` on the Mac decodes it and [Playout](../Mac/Sources/Playout.swift) writes it into `PlayoutBuffer`.
6. An `AVAudioSourceNode` in [AudioOutput](../Mac/Sources/AudioOutput.swift) reads the buffer at 48 kHz and plays into the device with UID `SideMic_UID`. If that device is not usable, nothing plays. The default output is never a fallback. There is no mixer in between, because it would filter and delay the voice.
7. The driver keeps what was written and returns it to any app that records from SideMic.

The iPhone keeps capturing with the screen locked (the `audio` background mode). If it is in the background and has had no connection for 5 minutes, it stops the microphone.

## Realtime threads

| Thread | Rule in the code |
|---|---|
| iPhone capture block | Copy only: no allocation, locks, logging or Swift concurrency. `SampleRing` is single writer, single reader, with acquire and release counters ([RingCounter.h](../iOS/App/Services/RingCounter.h)). When full, new samples are dropped. |
| Mac render block | Only calls `PlayoutBuffer.render`. That takes one `OSAllocatedUnfairLock`, shared with the network queue's `write`. It is not lock-free. |
| Driver I/O | No locks. Each ring slot has an atomic sample and an atomic frame number. |

## Pairing

The Mac creates a [Pairing](../MicKit/Sources/MicKit/Pairing.swift): a random UUID, the computer name and a 32-byte key from `SecRandomCopyBytes`. It is encoded as

```
sidemic://pair?id=<uuid>&name=<mac name>&key=<64 hex characters>
```

and shown as a QR code. The iPhone reads it with the in-app scanner, or receives it as a link. Both sides store it in the Keychain. The code asks for `AfterFirstUnlockThisDeviceOnly`; the Mac code does not opt into the data protection keychain, so do not rely on that attribute on macOS. Reset pairing on the Mac makes a new ID and key.

## Transport

- Discovery: Bonjour type `_sidemic._tcp`, instance name equal to the pairing UUID. The Mac listens, the iPhone connects.
- TCP with no delay, keepalive (idle 2 s, interval 1 s, 3 probes), 5 s connect timeout, service class interactive voice.
- TLS with a pre-shared key: the 32-byte key, identity the pairing UUID, ciphersuite `TLS_PSK_WITH_AES_128_GCM_SHA256`, maximum version TLS 1.2. The code adds this suite and sets no minimum version.
- One iPhone is played at a time. A connection takes over when its audio starts, not when it opens, so a leftover retry does not cut off the one in use.
- At most 8 connections wait at a time, and one that does not prove within 5 seconds that it holds the key is closed. When the list is full, connections that have not proved they hold the key go first.
- Data flows one way, iPhone to Mac. The iPhone drops new blocks while 20 are still unsent, because old audio is worthless on a live call, and reconnects after a failure.

### Packet format

Each packet is an 8-byte header followed by samples ([AudioPacket](../MicKit/Sources/MicKit/AudioPacket.swift)).

| Offset | Size | Field |
|---|---|---|
| 0 | 1 | Version, `1` |
| 1 | 1 | Flags, bit 0 = muted |
| 2 | 4 | Sample rate, big-endian |
| 6 | 2 | Payload length in bytes, big-endian |
| 8 | n | Mono Int16 samples, little-endian |

The receiver rejects a wrong version, a rate outside 8000 to 192000 Hz, and a length that is zero, odd or over 8192 bytes.

Released apps speak this format, so a change to it must stay compatible with them.

## Playout buffer

[PlayoutBuffer](../MicKit/Sources/MicKit/PlayoutBuffer.swift) sits between Wi-Fi and the Mac's audio clock.

- Playback starts once 40 ms is buffered.
- It converts the sample rate by linear interpolation.
- It changes playback speed by at most 0.5% to absorb the difference between the two clocks.
- Above 200 ms it jumps ahead to 40 ms (a skip).
- When empty it outputs silence and buffers again (a dropout).

## Driver

A Core Audio `AudioServerPlugIn` built on [libASPL](https://github.com/gavv/libASPL): one device, 48 kHz, mono, 32-bit float, with an input and an output stream. It cannot be the device for system sounds. The ring holds 65536 frames. Each slot records which frame it holds, so old audio is not replayed when writing stops, and the slots are cleared when I/O restarts. It uses libASPL's no-op tracer.

The Mac app does not talk to the driver directly. It plays into it like any audio device.

## Mac input switching

`main` only. [InputSwitcher](../Mac/Sources/InputSwitcher.swift) can set the system default input to SideMic while the iPhone is sending: ask (the default), automatic, or off. It restores the earlier input 5 seconds after the audio stops, and leaves alone a microphone you picked by hand.

## Choices and trade-offs

| Choice | What it gives | What it costs |
|---|---|---|
| Own virtual device | Any Mac app can pick SideMic as a microphone, and the driver code is small enough to read | Installing it needs an administrator and restarts Core Audio |
| Pre-shared key, not certificates | The QR code is the whole trust setup: a device without it cannot connect | One key shared by all paired iPhones, no forward secrecy, no per-device removal |
| Mac app not sandboxed | Set in [Mac/project.yml](../Mac/project.yml). It comes from outside the Mac App Store, so a sandbox is not required | No sandbox limit on the app if it has a bug |
| TCP with drop-if-behind | Ordered, encrypted stream from the system's networking | A lost packet delays those behind it, which the buffer turns into a dropout or skip |
