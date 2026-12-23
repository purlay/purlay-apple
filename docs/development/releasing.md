# Releasing

Each platform releases on its own: its own version, changelog, tag and workflow
([ADR 0007](../decisions/0007-releases-per-platform.md)). A release never runs the tests again; it builds the commit that main's
CI already passed.

| | Mac | iPhone and iPad |
|---|---|---|
| Version | `MARKETING_VERSION` in `Config/macOS.xcconfig` | `MARKETING_VERSION` in `Config/iOS.xcconfig` |
| Changelog | `Apps/macOS/CHANGELOG.md` (it is also the release notes, rendered by `scripts/release-notes`) | `Apps/iOS/CHANGELOG.md` |
| Tag | `macos/vX.Y.Z` | `ios/vX.Y.Z` |
| Workflow | `release-macos.yml`: signed, notarized, stapled, a signed Sparkle appcast, a GitHub release, the stable feed | `release-ios.yml`: an unsigned Release archive (until TD-005) |
| Runbook | [release-macos.md](../runbooks/release-macos.md) | below |
| Expected time | 4–6 minutes from the tag, after the environment is approved | 3–5 minutes |
| Blocker | TD-019: no release until installed Macs have a feed that moves (owner: DNS for `updates.purlay.app`, then the bridge, 0.3.2 in purlay-macos, from its `v0.3.1` tag; [runbook](../runbooks/mac-update-feed.md)) | TD-005 |

## Versions, changelogs and build numbers

- **Write the change, not the number.** A change goes into the newest section under one of the template's headings, in this order:
  **New**, **Improved**, **Fixed**, **Security**. After a release, open the next section as `## [Unreleased]`.
- **`scripts/version set ios|macos` makes the version** and writes it to the changelog and to `MARKETING_VERSION`, counting from the
  last released section:

  | The section holds | Version | Example |
  |---|---|---|
  | anything under New | the middle number goes up | 0.3.1 → 0.4.0 |
  | only Improved, Fixed or Security | the last number goes up | 0.3.1 → 0.3.2 |
  | whatever it holds, when the owner asks for a major version | `scripts/version major ios\|macos` | 0.4.2 → 1.0.0 |

- `scripts/ci/changelog-versions` (in CI's `changes` job) refuses a changelog that leaves the template, a version that does not
  follow it, and Mac notes that cannot be published.
- At release, `scripts/version ship ios|macos` dates the section; the gate refuses a tag on a version with no date. The Mac's notes accept only paragraphs,
  level-three headings, bullets and bold text; check them with `scripts/release-notes X.Y.Z "$(mktemp -d)"`.
- The build number is the commit count at the tagged commit (`scripts/build-number`), the same for both apps, and always above
  11, the Mac's 0.3.1 (Sparkle offers only a higher build).

## What every release workflow does first: the gate

`scripts/ci/release-gate` refuses to go on unless the tag is `<platform>/v` plus the configured version, the changelog has that
version's section, and **the tagged commit has a successful `ci.yml` run on main whose `simulator` job passed, or was left out because the pull request
passed it on the same tree** (both read from
the GitHub API: no pull request waits for the simulator, so main's run is where a release learns the iOS tests passed). A run by hand that
is not on a tag is a rehearsal: the tag and CI conditions become warnings, and nothing is published.

## The iPhone and iPad app, until its upload is built

How it will ship is decided ([0013](../decisions/0013-the-app-store-build-has-its-own-licence.md)): TestFlight, then the same build
to App Review, live when Apple approves it. The upload is not built yet (TD-005). Meanwhile an `ios/vX.Y.Z` tag on a commit that passed CI makes an
unsigned Release archive for `generic/platform=iOS`, kept as the run's artefact for 14 days with its digest; *Actions → Release
iOS → Run workflow* rehearses the same from any branch. The archive is a proof that the release path works, not something to
install.

```sh
git switch main && git pull
git tag ios/vX.Y.Z && git push origin ios/vX.Y.Z
```

## The `release` environment

The Mac's signing material exists only as secrets of the `release` environment, which requires the owner's approval for each
run and accepts only `main` and `macos/v*` tags ([.github/settings.md](../../.github/settings.md)):

| Secret | What |
|---|---|
| `MACOS_CERTIFICATE_P12` | the Developer ID Application certificate and key, PKCS#12, base64 |
| `MACOS_CERTIFICATE_PASSWORD` | its password |
| `APP_STORE_CONNECT_API_KEY_P8` | an App Store Connect API key for notarization (the `.p8` file, base64), Developer role |
| `APP_STORE_CONNECT_KEY_ID` | that key's id |
| `APP_STORE_CONNECT_ISSUER_ID` | the issuer id of the team's keys |
| `SPARKLE_PRIVATE_KEY` | Sparkle's EdDSA private key; its public half is `SUPublicEDKey` in `Apps/macOS/Info.plist` |

The job that uses them builds and signs, and cannot write to the repository; the job that publishes holds no secret. The keychain
it makes, the certificate and the API key are deleted at the end of the job whatever happened. Rotating any of them:
[signing-credentials.md](../runbooks/signing-credentials.md), [rotate-sparkle-key.md](../runbooks/rotate-sparkle-key.md).
