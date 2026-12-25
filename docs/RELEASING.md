# Releasing Tbaredge

Tbaredge ships as a universal (`arm64` + `x86_64`) macOS app on GitHub Releases, with:
- `Tbaredge-<version>.dmg` — drag-to-Applications installer for users
- `Tbaredge-<version>.zip` — Sparkle auto-update archive
- `appcast.xml` — Sparkle feed (when an EdDSA signing key is configured)
- `SHA256SUMS.txt` — SHA-256 checksums

Developer ID signing, Apple notarization, and Sparkle EdDSA signing are all wired in and activate automatically when their credentials are present. Without them, releases fall back cleanly to an ad-hoc signed build.

## One-time setup (for signed, notarized, auto-updating releases)

### 1. Sparkle EdDSA keys
Run Sparkle's key generator once on your Mac (after `swift package resolve`):

```sh
.build/artifacts/sparkle/Sparkle/bin/generate_keys
```

This creates an Ed25519 keypair in your macOS Keychain and prints the public key (`SUPublicEDKey`). To export the private key for GitHub Actions:

```sh
.build/artifacts/sparkle/Sparkle/bin/generate_keys -x sparkle_eddsa_private.key
```

Store its contents in the `SPARKLE_PRIVATE_KEY` GitHub secret, delete the local file, and commit the public key into `Resources/Info.plist` under `SUPublicEDKey` (it isn't secret). With it committed, every release, local or CI, stops unless it can also publish a signed update feed. The `SPARKLE_PUBLIC_KEY` secret can override it, but doesn't protect local releases. The two keys must be set together: the release stops if one is missing or they don't match, because installed copies would reject the update.

### 2. Apple Developer ID & notarization
1. Create a **Developer ID Application** certificate in Apple Developer and export it from Keychain Access as a `.p12` file.
2. Base64-encode it: `base64 -i DeveloperID.p12 | pbcopy`.
3. Create an app-specific password at [account.apple.com](https://account.apple.com) for `notarytool`.

For local releases, store credentials once in Keychain:

```sh
xcrun notarytool store-credentials "tbaredge-notary" \
  --apple-id "you@example.com" \
  --team-id "YOURTEAMID" \
  --password "xxxx-xxxx-xxxx-xxxx"
```

### 3. GitHub Actions secrets
Add these repository secrets in **Settings → Secrets and variables → Actions** (all optional — omitting a group skips that step):

| Secret | Purpose |
|---|---|
| `DEVELOPER_ID_CERT_P12` | Base64-encoded Developer ID Application `.p12` |
| `DEVELOPER_ID_CERT_PASSWORD` | Password used when exporting the `.p12` |
| `DEVELOPER_ID_IDENTITY` | Optional explicit identity hash/name (auto-detected from `.p12` if omitted) |
| `APPLE_ID` | Apple ID email for `notarytool` |
| `APPLE_TEAM_ID` | 10-character Apple Team ID |
| `APPLE_APP_PASSWORD` | App-specific password for `notarytool` |
| `SPARKLE_PUBLIC_KEY` | Public EdDSA key (`SUPublicEDKey`) |
| `SPARKLE_PRIVATE_KEY` | Private EdDSA key for `generate_appcast` |

## Cutting a release

### Via GitHub Actions (recommended)
1. Update `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist` and commit on `main`. `CFBundleVersion` must go up every time, because Sparkle compares it; the workflow stops if it isn't higher than the latest release.
2. Tag and push:

```sh
git tag v0.3.0
git push origin v0.3.0
```

`.github/workflows/release.yml` runs `swift test`, builds a universal `.app`, signs and notarizes it (when secrets are present), builds the DMG, ZIP, `appcast.xml`, and `SHA256SUMS.txt`, and publishes the GitHub Release.

A tag with a suffix, such as `v0.4.0-beta.1`, is published as a pre-release and is not offered to existing users.

You can also run the workflow manually via **Actions → Release → Run workflow** to inspect build artifacts without creating a GitHub Release.

### Locally

```sh
# Ad-hoc test package
TBAREDGE_SIGN_IDENTITY=- scripts/release.sh 0.3.0 3

# Signed, notarized, with Sparkle appcast from Keychain
TBAREDGE_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
APPLE_NOTARY_PROFILE="tbaredge-notary" \
TBAREDGE_SPARKLE_PUBLIC_KEY="<public-key>" \
SPARKLE_KEYCHAIN=1 \
scripts/release.sh 0.3.0 3
```

Outputs are written to `build/release/`. Builds are universal unless `TBAREDGE_UNIVERSAL=0`. Without `TBAREDGE_SIGN_IDENTITY`, the script uses your Developer ID certificate if you have one and otherwise signs ad-hoc; it never picks an Apple Development certificate.
