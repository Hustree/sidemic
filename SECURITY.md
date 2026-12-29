# Security

## Report a problem

Report it privately through GitHub: open this repository's **Security** tab, then **Report a vulnerability**. If you have no GitHub account, use the email address on the [SideMic page](https://joshua-bascos.vercel.app/sidemic). Please do not open a public issue.

Say which version you used, what you did and what happened. Never include your pairing code, key or URL.

There is no promised response time.

## Scope

In scope: the iPhone app, the Mac app, the audio driver, the shared package, the installer and its script.

Problems in iOS, macOS or libASPL itself belong with their owners, though a note is welcome if SideMic is affected.

## Supported versions

Fixes land on `main` first, then in the next release. Older releases are not patched. The [README](README.md#versions) lists what changed in Mac 1.1.1 and iPhone 1.0.1. If you have the Mac app 1.0.0, please update.

## Known limits

These are part of the current design, listed in the [README](README.md#known-limits):

- One shared key per Mac, and no forward secrecy
- Anyone who has the pairing code can connect
- Any Mac app with microphone access can record the SideMic input, and any app can play into the device
- The service is visible on the local network
- No independent audit, and no byte-for-byte proof that a signed download matches the source

To check a download, see [docs/VERIFY.md](docs/VERIFY.md).
