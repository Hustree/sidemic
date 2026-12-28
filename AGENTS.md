# AGENTS.md

The instructions for coding agents working on SideMic.

## The project

SideMic turns an iPhone into a microphone for a Mac: an iPhone app, a Mac menu bar app, a virtual audio driver and a shared Swift package. Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) before changing audio, networking or pairing.

| Path | Contents |
|---|---|
| `MicKit/` | Packet format, pairing, transport, playout buffer |
| `iOS/App/` | iPhone app: `App/`, `Features/`, `Services/`, `DesignSystem/`, `Debug/` |
| `iOS/Tests/` | iPhone tests |
| `Mac/Sources/`, `Mac/Tests/` | Mac app and tests |
| `Driver/` | `Driver.cpp`, `CMakeLists.txt`, `Tests/DriverTest.cpp` |
| `scripts/` | Build and release scripts; `scripts/dev/` is a stand-in Mac for the simulator |
| `design/`, `docs/` | Brand files and documentation |

`iOS/project.yml` and `Mac/project.yml` are the source of the Xcode projects. Never edit a generated `.xcodeproj`. XcodeGen also writes the iPhone `Info.plist` from `project.yml`, so change keys there.

## Build and test

Needs Xcode, and `brew install xcodegen cmake`. Run from the repository root.

```sh
(cd MicKit && swift test --parallel)

cmake -S Driver -B build/driver -DCMAKE_BUILD_TYPE=Release
cmake --build build/driver --parallel
ctest --test-dir build/driver --output-on-failure

(cd Mac && xcodegen generate && xcodebuild test -project SideMicMac.xcodeproj -scheme SideMicMac -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO)

xcrun simctl list devices available   # pick an iPhone ID
(cd iOS && xcodegen generate && xcodebuild test -project SideMic.xcodeproj -scheme SideMic -destination 'id=SIMULATOR_ID' CODE_SIGNING_ALLOWED=NO)
```

- The first driver build downloads libASPL from GitHub.
- One Mac test (`AppModelTests/testKeychainPairingIsKeptBetweenLaunches`) writes and deletes a temporary Keychain item.
- To see the iPhone app: `scripts/run-simulator.sh --with-test-mac`. Debug builds also accept `-demo <state>` ([Demo.swift](iOS/App/Debug/Demo.swift)).

## Hard rules

- **Realtime audio threads.** iPhone capture block: copy into the ring only, no allocation, locks, logging or async work. Driver I/O handlers: atomics only, no locks or allocation. Mac render block: only `PlayoutBuffer.render`; add nothing that allocates, logs or waits beyond its existing short lock.
- **Never log or print** the pairing key, the pairing URL, audio, or the names of people, Macs or microphones. Discard the output of any command that takes the pairing URL, such as `simctl openurl`.
- **Mute happens on the iPhone**, before sending. Real samples must not leave the phone while muted.
- **Audio is never written to disk**, and no analytics, accounts or server calls are added.
- **No third-party packages** except libASPL in the driver, pinned by commit.
- **Fixed identifiers.** Released apps and installs depend on them:
  - Bundle IDs `com.joshuabascos.sidemic`, `com.joshuabascos.sidemic.mac`, `com.joshuabascos.sidemic.driver`; package ID `com.joshuabascos.sidemic.pkg`
  - Keychain services `com.joshuabascos.sidemic.pairing` (iPhone), `com.joshuabascos.sidemic.mac` (Mac)
  - URL `sidemic://pair`, Bonjour `_sidemic._tcp`
  - Device UID `SideMic_UID`, model UID `SideMic_Model`, plug-in factory UUID in `Driver/CMakeLists.txt`
  - Install paths `/Applications/SideMic.app`, `/Library/Audio/Plug-Ins/HAL/SideMic.driver`
- **Wire format compatibility.** The released iPhone app and Mac installer must keep working with each other and with new builds. Do not change the packet header, TLS setup or pairing URL without a compatible path.
- **Colours come from theme tokens** (`iOS/App/DesignSystem/`, `Mac/Sources/Theme.swift`). Never a literal colour in feature code.
- **Do not type the app name into iPhone text.** Use `AppInfo.name` (Mac: `AppName.display`). [SourceRuleTests](iOS/Tests/SourceRuleTests.swift) checks this and the colour rule in `iOS/App` only, so check Mac code yourself.

## Design and writing

- Follow [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md) and [docs/ONBOARDING.md](docs/ONBOARDING.md). Record a new visual decision there in the same change.
- State is never shown by colour alone. Keep VoiceOver, Dynamic Type, Reduce Motion and Increase Contrast working.
- Short, plain sentences in UI, comments and docs. No marketing words, no invented numbers or claims, no em-dashes, no emoji.
- Comments say why, not what.

## Ask the maintainer first

Do not do any of these on your own:

- Use `sudo`, install or remove the driver or package, or restart Core Audio
- Sign, notarise, upload, tag or release anything (`scripts/notarise-mac.sh`, `scripts/testflight.sh`)
- Open the built Mac app: it shares the pairing and settings of an installed SideMic
- Change signing settings, fixed identifiers or the wire format
- Add a dependency or a permission

## Before you call it done

1. Run the tests for every part you touched. A change in `MicKit/` means MicKit, Mac and iPhone tests.
2. Read the output. Report failures and skipped steps as they are.
3. For screen changes, look at the screen in light, dark and large text.
4. If behaviour changed, update `README.md`, `docs/` and the privacy text so every claim still matches the code. Note what is not yet in a released build.
