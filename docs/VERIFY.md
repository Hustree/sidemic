# Check your download

Do this before you install `SideMic.pkg`. Nothing here installs anything or needs your password.

## By hand

In Terminal, in the folder that holds the download:

```sh
shasum -a 256 SideMic.pkg
pkgutil --check-signature SideMic.pkg
spctl --assess --type install -vv SideMic.pkg
```

For SideMic 1.0.0 you should see:

- the SHA-256 `cc6f1662f9f6e3a09e333f5fa2cae5cb574e3563fa06078b9a9495ecc0105077`
- `Developer ID Installer: Joshua Bascos (428N8D5227)`
- `accepted` and `source=Notarized Developer ID`

The signature says who made the file and that it has not changed since. Notarised means Apple scanned it
for known malware. Neither one says the app is free of bugs.

If anything differs, do not install it.

## With the script

From a copy of this repository:

```sh
scripts/verify-download.sh ~/Downloads/SideMic.pkg
```

It repeats the checks above and also:

- lists every file the installer would put on your Mac, and where
- prints the install script in full
- checks the signature, team, hardened runtime and entitlements of the app and the audio driver
- lists the libraries and frameworks they link to

Each check prints `PASS`, `FAIL` or `SKIP`. It ends with `RESULT: PASS` (exit status 0) or `RESULT: FAIL`
(exit status 1). Exit status 2 means it could not run, for example when the path is wrong.

The known checksums are in [checksums.txt](checksums.txt).

The script needs only macOS. Without Apple's Command Line Tools (`xcode-select --install`) it has no
`stapler` or `otool`, so it prints `SKIP` for the attached notarisation ticket and for the linked libraries.
The Gatekeeper check still runs.

The install script restarts Core Audio (`killall coreaudiod`), so sound stops for a moment. It runs as root,
like any installer script. The app goes to `/Applications/SideMic.app` and the driver to
`/Library/Audio/Plug-Ins/HAL/SideMic.driver`. To remove both, run `sudo scripts/uninstall-mac.sh`.

## Watch what it does on the network

With the Mac app running:

```sh
lsof -nP -a -i -p "$(pgrep -x SideMic)"   # open network sockets
nettop -p "$(pgrep -x SideMic)"           # live traffic, press q to leave
```

Measured on 1.0.0 with no iPhone connected: one line, a TCP socket in `LISTEN` state on a port that macOS
picks (`TCP *:61073 (LISTEN)` that time), and no traffic.

What the source says you should see with an iPhone connected (not measured here): a second TCP connection,
between your Mac and your iPhone's address on your local network, with bytes coming in while you are live.
The audio is encrypted with the key from pairing.

The Mac app's source has no web address to call and no analytics. So a connection from SideMic to an address
on the internet would be a surprise: please report it. To find your Mac, SideMic uses Bonjour
(`_sidemic._tcp`). macOS sends those messages in its own `mDNSResponder` process, not in SideMic.

If you want to be asked before any app connects out, a firewall such as
[Little Snitch](https://www.obdev.at/products/littlesnitch/) can do that. It is optional and not made by us.

The audio driver runs inside Core Audio, not inside the app, so these commands do not cover it. Its source is
[Driver/Driver.cpp](../Driver/Driver.cpp).

## Compare with the source

You can build 1.0.0 yourself and compare. You need Xcode, XcodeGen and CMake. The driver build downloads
[libASPL](https://github.com/gavv/libASPL) at a fixed commit.

```sh
git checkout v1.0.0
scripts/build-mac.sh   # builds and tests, signs with no identity, installs nothing

pkgutil --expand-full ~/Downloads/SideMic.pkg build/published
pub=build/published/SideMic-component.pkg/Payload
own=build/pkg-work/root
mkdir -p build/compare
for f in Applications/SideMic.app Library/Audio/Plug-Ins/HAL/SideMic.driver; do
  diff -rq -x _CodeSignature -x MacOS "$pub/$f" "$own/$f" && echo "other files match: $f"
  for arch in arm64 x86_64; do
    for side in pub own; do
      if [ $side = pub ]; then from="$pub"; else from="$own"; fi
      lipo "$from/$f/Contents/MacOS/SideMic" -thin $arch -output build/compare/$side
      codesign --remove-signature build/compare/$side
      strip -S build/compare/$side   # drop debug entries, which hold folder names
    done
    echo "$f $arch differing bytes: $(cmp -l build/compare/pub build/compare/own | wc -l)"
  done
done
```

`build/published` must not exist before you start.

### What we measured

Built from the 1.0.0 source on the same Mac and tools as the release (macOS 27.3, Xcode 27.3 build 27C47),
in a different folder:

| What | Result |
|---|---|
| `Info.plist` (with version numbers), `PkgInfo`, icon, `Assets.car`, libASPL licence | identical |
| Linked libraries, symbol names, text strings, disassembled code | identical |
| Driver program, both architectures, after the steps above | identical, 0 bytes differ |
| App program, both architectures, after the steps above | 15 or 16 bytes differ: the build's UUID |

### What cannot match

- The `.pkg` file and the signed programs. A signature and its timestamp are made with a private key, so your
  build will never have the same SHA-256.
- The app's UUID, a build ID that differed between our builds.
- Debug entries in the app program. The published app still carries them, including the folder paths of the
  Mac that built it. Yours will carry your own.
- With another Xcode, macOS SDK or CMake version, the compiled code can differ much more. We have not
  measured that. A difference then is not proof of tampering, and only the source can be judged.

A match shows the published programs came from this source and these tools. It does not show that the source
is safe: read it for that.
