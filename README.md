# SideMic

SideMic turns an iPhone into a microphone for a Mac. The iPhone sends its audio over your local network, encrypted, to a small Mac app that plays it into a virtual microphone any app can pick.

[![Licence: MIT](https://img.shields.io/badge/licence-MIT-blue.svg)](LICENSE)

<img src="design/store/screens/live.png" alt="iPhone screen while live" width="260"> <img src="design/store/screens/muted.png" alt="iPhone screen while muted" width="260">

This repository is public so that you can check what a microphone app and an audio driver do before you trust them.

## Get it

- iPhone (iOS 17 or later): [App Store](https://apps.apple.com/app/id6850658716)
- Mac (macOS 14 or later): [download the installer](https://joshua-bascos.vercel.app/sidemic)

To check a download before you run it, see [docs/VERIFY.md](docs/VERIFY.md). Setup help is in [docs/SUPPORT.md](docs/SUPPORT.md), an AI assistant can follow the [setup file](https://joshua-bascos.vercel.app/sidemic/setup.md), and the privacy policy is in [docs/PRIVACY.md](docs/PRIVACY.md).

## Versions

The published Mac installer is 1.1.1 (tag `v1.1.1`). iPhone app 1.0.1 is tag `ios-v1.0.1`, and reaches the App Store after Apple's review.

New on the Mac since 1.0.0:

- Asking to switch the Mac's sound input to SideMic, switching it, and putting the old one back ([InputSwitcher.swift](Mac/Sources/InputSwitcher.swift)).
- The log file and the Show log button ([EventLog.swift](Mac/Sources/EventLog.swift)).
- Starting the audio engine once with silence when the app opens, so the first words are not lost ([AudioOutput.swift](Mac/Sources/AudioOutput.swift)).
- Hiding the pairing code once an iPhone has connected, until you ask for it ([PanelView.swift](Mac/Sources/PanelView.swift)).
- Closing connections that do not prove within 5 seconds that they hold the key, and keeping at most 8 waiting ([Transport.swift](MicKit/Sources/MicKit/Transport.swift)).
- Shipping the Apple licence notices inside the driver, and leaving build folder names out of the Mac app.

New on the iPhone since 1.0:

- Saying when a pairing came from a link, and stopping the microphone when a link opens that screen ([PairConfirmView.swift](iOS/App/Features/Pairing/PairConfirmView.swift)).
- Guarding the capture and connection callbacks against a data race between threads.
- Starting over after 8 seconds when a connection gets stuck before it opens, such as when something else on the network floods the Mac ([Transport.swift](MicKit/Sources/MicKit/Transport.swift)).

## How it works

```mermaid
flowchart LR
  mic[iPhone mic] --> ios[iPhone app]
  ios -- "TLS, pre-shared key, local network" --> mac[Mac menu bar app]
  mac --> drv[SideMic virtual device]
  drv --> apps[Call or recording app]
  mac -. "QR code carries the key" .-> ios
```

The Mac makes a random key and shows it in a QR code. The iPhone scans it, finds the Mac with Bonjour, and sends 10 ms blocks of audio. Details are in [ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Check it yourself

| Claim | Where to look |
|---|---|
| No analytics, accounts or project server. The apps use no third-party code; only the driver does (libASPL). | [Package.swift](MicKit/Package.swift), [iOS/project.yml](iOS/project.yml), [Mac/project.yml](Mac/project.yml), [Driver/CMakeLists.txt](Driver/CMakeLists.txt). The only web addresses in the app code are in [AppLinks.swift](iOS/App/App/AppLinks.swift): text you can type, and a privacy link you can tap. The iPhone [privacy manifest](iOS/App/Resources/PrivacyInfo.xcprivacy) declares no tracking and no collected data. |
| Audio goes to the paired Mac, found on the local network. | `MicClient.connect` in [Transport.swift](MicKit/Sources/MicKit/Transport.swift) connects only to the `_sidemic._tcp` service in `local.` that is named after the paired Mac's ID. |
| The connection is encrypted and needs the key. | `MicTransport.parameters` in [Transport.swift](MicKit/Sources/MicKit/Transport.swift). [TLSTests.swift](MicKit/Tests/MicKitTests/TLSTests.swift) checks that each end refuses a wrong key, that the iPhone refuses a server with a certificate instead of the key, and that the Mac refuses a client with no key or no encryption. |
| Muted sends silence. | `blockHandler` in [MicViewModel.swift](iOS/App/Features/Mic/MicViewModel.swift) replaces the samples with zeros on the iPhone, before the network. Test `testMuteSendsZerosAndUnmuteRestores` in [MicViewModelTests.swift](iOS/Tests/MicViewModelTests.swift). The microphone stays open while muted. |
| SideMic does not record audio. | Audio lives only in short memory buffers: [SampleRing.swift](iOS/App/Services/SampleRing.swift), [PlayoutBuffer.swift](MicKit/Sources/MicKit/PlayoutBuffer.swift), [Driver.cpp](Driver/Driver.cpp). The one file the Mac code writes itself is the text log in [EventLog.swift](Mac/Sources/EventLog.swift) (`main` only), which holds events, not audio. |
| The Mac app does not use a Mac microphone. | It plays into the SideMic device only ([AudioOutput.swift](Mac/Sources/AudioOutput.swift)), and [Mac/project.yml](Mac/project.yml) declares no microphone usage text and no microphone entitlement. |
| What the installer puts on your Mac. | `/Applications/SideMic.app` and `/Library/Audio/Plug-Ins/HAL/SideMic.driver`: [build-mac.sh](scripts/build-mac.sh). |
| What runs as root. | The installer, including one [postinstall script](scripts/pkg/postinstall) that restarts Core Audio. The source adds no launch daemon or login item. The driver is loaded by Core Audio, not by the app, and [Driver.cpp](Driver/Driver.cpp) has no network or file code of its own. |
| The Mac app is not sandboxed. | `ENABLE_APP_SANDBOX: false` in [Mac/project.yml](Mac/project.yml); the hardened runtime is on. It comes from outside the Mac App Store, which does not allow installing an audio driver like this one. The app has the same access as other unsandboxed apps you run. |

You can also ask an AI assistant to do the reading. Start it in a clone of this repository:

> Read AGENTS.md and the source. Check each claim in the README table against the code, and list every network call, file write and script that runs as root. Tell me what you could not confirm.

It can miss things or be wrong, so ask for file names and line numbers and look at them.

## Known limits

- **One shared key per Mac.** Every iPhone paired with that Mac uses the same key. It changes only when you choose Reset pairing on the Mac.
- **The QR code is the key.** Treat it like a password. Someone who copies it can send audio to your Mac, or pose as your Mac to your iPhone.
- **No forward secrecy.** Someone who records your network traffic and later gets the key can decrypt that audio.
- **Scan inside the app.** Prefer Scan to connect in SideMic over the iPhone's Camera app. The Camera app passes the key on as a `sidemic://` link, and iOS does not reserve a link scheme for one app. A link can also reach you from a web page or message, so do not pair from one you did not ask for.
- **Other Mac apps can listen.** Any app with microphone access can record the SideMic input.
- **Other Mac apps can also speak.** The device has an output side (that is how SideMic feeds it), so any app that plays into it is heard on the SideMic microphone.
- **Your network can see that SideMic is there.** The Bonjour service is named with a random ID, but its records also carry your Mac's network name. Traffic timing is visible.
- **Not independently audited.**
- **A signed download cannot match your own build byte for byte.** Signing and timestamps change the files, and Apple processes App Store builds. For the Mac installer, [docs/VERIFY.md](docs/VERIFY.md) shows how close 1.1.1 comes once signatures are removed. There is no such comparison for the iPhone app.

To report a security problem, see [SECURITY.md](SECURITY.md).

## Build and test

Tested with macOS 27.3 on Apple silicon, Xcode 27.3, XcodeGen 2.44.1 and CMake 4.0.3. Older versions are untested. No Apple developer account is needed for the steps below.

```sh
brew install xcodegen cmake
git clone https://github.com/Hustree/sidemic.git && cd sidemic
```

Run everything below from the repository's top folder.

Shared code:

```sh
(cd MicKit && swift test --parallel)
```

Driver (the first build downloads libASPL from GitHub at a pinned commit):

```sh
cmake -S Driver -B build/driver -DCMAKE_BUILD_TYPE=Release
cmake --build build/driver --parallel
ctest --test-dir build/driver --output-on-failure
```

Mac app:

```sh
(cd Mac && xcodegen generate && xcodebuild test -project SideMicMac.xcodeproj -scheme SideMicMac -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO)
```

One test, `AppModelTests/testKeychainPairingIsKeptBetweenLaunches`, writes and then deletes a temporary Keychain item.

iPhone app (pick a simulator ID from `xcrun simctl list devices available`):

```sh
(cd iOS && xcodegen generate && xcodebuild test -project SideMic.xcodeproj -scheme SideMic -destination 'id=SIMULATOR_ID' CODE_SIGNING_ALLOWED=NO)
```

Two tests look for data races and can only fail with the Thread Sanitizer on. Use `swift test --sanitize=thread` for the shared code. For the iPhone app, put `TEST_RUNNER_TSAN_OPTIONS=halt_on_error=1` before `xcodebuild` and add `-enableThreadSanitizer YES`. CI does not run the sanitizer.

`scripts/run-simulator.sh --with-test-mac` runs the iPhone app in a simulator against a stand-in Mac.

Installer:

```sh
scripts/build-mac.sh
```

This writes `build/SideMic.pkg`, not signed for distribution and not notarised. Installing it adds files to `/Applications` and `/Library/Audio/Plug-Ins/HAL` and restarts Core Audio.

To run on a real iPhone, change `DEVELOPMENT_TEAM` and the bundle IDs in `iOS/project.yml`. If you publish a fork, also change [AppLinks.swift](iOS/App/App/AppLinks.swift), which points at this project's site.

## Uninstall

On the iPhone, open Settings in SideMic, tap Unpair, then delete the app. On the Mac, quit SideMic and run:

```sh
sudo rm -rf /Applications/SideMic.app /Library/Audio/Plug-Ins/HAL/SideMic.driver
sudo killall coreaudiod
```

Sound stops for a moment after the second line. [uninstall-mac.sh](scripts/uninstall-mac.sh) does the same. Neither removes your pairing, settings or log. To remove those too:

```sh
security delete-generic-password -s com.joshuabascos.sidemic.mac
defaults delete com.joshuabascos.sidemic.mac
rm -rf ~/Library/Logs/SideMic
sudo pkgutil --forget com.joshuabascos.sidemic.pkg
```

## Repository map

| Path | What is there |
|---|---|
| [MicKit/](MicKit) | Shared Swift package: packet format, pairing, transport, playout buffer |
| [iOS/](iOS) | iPhone app and its tests |
| [Mac/](Mac) | Mac menu bar app and its tests |
| [Driver/](Driver) | Virtual audio device (C++, on libASPL) and its test |
| [scripts/](scripts) | Build, installer, simulator and uninstall scripts |
| [design/](design) | Icon, wordmark and screenshots |
| [docs/](docs) | Architecture, privacy, support, verification, design system |

[CONTRIBUTING.md](CONTRIBUTING.md) is for people, [AGENTS.md](AGENTS.md) is for coding agents.

## Licence

The code is under the [MIT licence](LICENSE). The licence does not cover the SideMic name, icon or logo. Third-party parts are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
