# Releasing

Each platform releases on its own: its own version, changelog, tag and workflow
([ADR 0007](../decisions/0007-releases-per-platform.md)). A release never runs the tests again; it builds the commit that main's
CI already passed.

| | Mac | iPhone and iPad |
|---|---|---|
| Version | `MARKETING_VERSION` in `Config/macOS.xcconfig` | `MARKETING_VERSION` in `Config/iOS.xcconfig` |
| Changelog | `Apps/macOS/CHANGELOG.md` (it is also the release notes, rendered by `scripts/release-notes`) | `Apps/iOS/CHANGELOG.md` |
| Tag | `macos/vX.Y.Z` | `ios/vX.Y.Z` |
| Workflow | `release-macos.yml`: signed, notarized, stapled, a signed Sparkle appcast, a GitHub release, the stable feed | `release-ios.yml`: signed, checked, uploaded to TestFlight; then `submit-ios.yml`: the same build to App Review |
| Runbook | [release-macos.md](../runbooks/release-macos.md) | [release-ios.md](../runbooks/release-ios.md) |
| Expected time | 4–6 minutes from the tag, after the environment is approved | 3–5 minutes |
| Blocker | none | TD-005: what App Review still lacks |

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

## The iPhone and iPad app: TestFlight, then App Review

Two workflows, because a person tries the build between them. `release-ios.yml` runs on the tag: `scripts/archive-ios` archives, signs
and exports the app, and reads from the finished package that push is set for production, no debugger may attach, transport
security is not relaxed, and the privacy manifest and the encryption answer are there; `scripts/app-store` then has Apple check
the package and uploads it. `submit-ios.yml` runs by hand from the same tag, so it submits exactly the build that was tried. It
submits nothing while the listing lacks something App Review asks for ([release-ios.md](../runbooks/release-ios.md)).

## The `release` environment

The signing material reaches a workflow only as secrets of the `release` environment, which requires the owner's approval for each
run and accepts only `main`, `macos/v*` and `ios/v*` tags ([.github/settings.md](../../.github/settings.md)):

| Secret | What |
|---|---|
| `MACOS_CERTIFICATE_P12` | the Developer ID Application certificate and key, PKCS#12, base64 |
| `MACOS_CERTIFICATE_PASSWORD` | its password |
| `APP_STORE_CONNECT_API_KEY_P8` | an App Store Connect API key for notarization (the `.p8` file, base64), Developer role |
| `APP_STORE_CONNECT_KEY_ID` | that key's id |
| `APP_STORE_CONNECT_ISSUER_ID` | the issuer id of the team's keys |
| `IOS_CERTIFICATE_P12`, `IOS_CERTIFICATE_PASSWORD` | the Apple Distribution certificate and key, PKCS#12, base64; its password |
| `IOS_PROVISIONING_PROFILE` | the App Store profile of `dev.purlay.ios`, base64 |
| `APP_STORE_SUBMIT_KEY_P8`, `APP_STORE_SUBMIT_KEY_ID` | a second API key, App Manager role: the upload, the testers' invitations and the submission |
| `TESTFLIGHT_TESTERS` | who is invited to TestFlight: email addresses, one on a line ([release-ios.md](../runbooks/release-ios.md#to-testflight)) |
| `SPARKLE_PRIVATE_KEY` | Sparkle's EdDSA private key; its public half is `SUPublicEDKey` in `Apps/macOS/Info.plist` |

The job that uses them builds and signs, and cannot write to the repository; the job that publishes holds no secret. The keychain
it makes, the certificate and the API key are deleted at the end of the job whatever happened. Rotating any of them:
[signing-credentials.md](../runbooks/signing-credentials.md), [rotate-sparkle-key.md](../runbooks/rotate-sparkle-key.md).
