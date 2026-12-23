# 0007. Each platform releases on its own, from a tag, trusting main's check

Status: accepted, 2026-11-26

**Context.** The Mac ships through Developer ID and Sparkle; iOS through TestFlight and the App Store ([0013](0013-the-app-store-build-has-its-own-licence.md)).
Sparkle offers an update only to a higher build number, and the Mac's 0.3.0 is build 10. Re-running every test on the release's machine takes 6 to 16 minutes on a hosted runner (measured: in the slowest run 505 s went
to the tests and 357 s to a cold signed build, and notarization took 35 s).

**Decision.**
- Each platform has its own `MARKETING_VERSION` (`Config/iOS.xcconfig`, `Config/macOS.xcconfig`), its own changelog
  (`Apps/iOS/CHANGELOG.md`, `Apps/macOS/CHANGELOG.md`) with a section for that version, its own tag (`ios/vX.Y.Z`,
  `macos/vX.Y.Z`) and its own workflow.
- Nobody picks a version: `scripts/version` makes it from the changelog. Something under New raises the middle number; anything
  else raises the last. The first number moves only when the owner asks for it. Changes stand under one template: New, Improved,
  Fixed, Security. CI refuses a changelog that leaves the template and a version that does not follow it.
- The build number is the commit count (`scripts/build-number`), so it only grows and is the same for both apps at one commit.
- A release does not run the tests again. It refuses a commit whose CI run on main did not succeed, builds Release from the
  compilation cache main keeps warm, and does only what a release adds: sign, notarize, staple, sign the appcast, publish, and
  attest the archive's provenance.
- A release is signed only in the `release` environment, which needs the owner's approval for each run; the job that
  publishes holds no secret; the job that signs cannot write to the repository. Notarization uses an App Store Connect API key.
- The owner's Macs hold the same credentials in their keychains, installed by `scripts/signing` from one encrypted disk image in
  the owner's iCloud Drive, whose passphrase is kept apart from it. It is the backup, and it signs what is not a release.
- The Mac's update feed is one address, stated once in `Config/macOS.xcconfig` (`PURLAY_UPDATE_FEED_URL`); a release fails
  unless the built app reads it. The stable feed is `https://updates.purlay.app/macos/appcast.xml`, served by this repository's
  GitHub Pages.
- Release tags cannot be moved or deleted: a wrong release is superseded by the next patch version.
- iOS, until its upload is built (TD-005): the tag makes an unsigned Release archive, kept as a workflow artefact, so the path stays working.

**Rejected.** *Leaving each Mac to iCloud Keychain:* it syncs passwords, not a certificate's private key. *A new certificate per
Mac:* a team has few Developer ID certificates. *The credentials in a private repository:* one leaked token would give them away
with their history. *One version and tag for both platforms:* they ship on different channels and schedules. *Re-running every lane at
release:* minutes of repeated work for a commit that already passed. *The run number as the build number:* it restarts with a new
workflow or repository; the commit count does not. *Xcode Cloud now:* it cannot publish the Sparkle feed or a GitHub release; the
checked-in project keeps it possible later. *The feed at a GitHub releases address:* "latest" follows whichever release is newest,
which could be the other platform's.

**Consequences.** A Mac release takes about four to six minutes ([ci.md](../development/ci.md)). A release depends on main's
cache being warm; a cold one is slower, not wrong. A failed release before publication is re-run, not re-tagged.
