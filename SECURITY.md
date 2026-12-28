# Security

## Report a problem

Report it privately through GitHub: open this repository's **Security** tab, then **Report a vulnerability**. Please do not open a public issue.

Say which version you used, what you did and what happened. Never include your pairing code, key or URL.

There is no promised response time.

## Scope

In scope: the iPhone app, the Mac app, the audio driver, the shared package, the installer and its script.

Problems in iOS, macOS or libASPL itself belong with their owners, though a note is welcome if SideMic is affected.

## Supported versions

Fixes go to the latest release and to `main`. Older releases are not patched.

## Known limits

These are part of the current design, listed in the [README](README.md#known-limits):

- One shared key per Mac, and no forward secrecy
- Anyone who has the pairing code can connect
- Any Mac app with microphone access can record the SideMic input, and any app can play into the device
- The service is visible on the local network
- No independent audit, and no byte-for-byte proof that a signed download matches the source

To check a download, see [docs/VERIFY.md](docs/VERIFY.md).
