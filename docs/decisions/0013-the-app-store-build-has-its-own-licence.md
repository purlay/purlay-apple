# 0013. The App Store build is released under its own licence, through TestFlight, and goes live when Apple approves it

Status: accepted, 2026-12-23

**Context.** The source is AGPL-3.0, and the App Store's terms restrict what a person may do with a copy in ways the AGPL does not
allow a distributor to add (Q-001, server decision D-338). The copyright holder is not bound by the licence given to others, and
the CLA lets them license contributions on other terms too.

**Decision.** The owner decided:
- The source stays AGPL-3.0. The build in the App Store is released by the copyright holder under Apple's standard licence
  agreement. Only code whose author the CLA covers may be in it.
- A release starts when the owner says so. A build goes to TestFlight first; once the owner has tried it, that same build is
  submitted to App Review.
- A version is submitted with the release type `AFTER_APPROVAL`, so it goes live by itself when Apple approves it.
- Submitting needs an App Store Connect key with the App Manager role. It is a second key, held only by the `release`
  environment; the key that notarizes the Mac app keeps the Developer role.
- The Mac app stays outside the App Store: it updates itself with Sparkle ([0007](0007-releases-per-platform.md)).

**Rejected.** *An App Store exception added to the AGPL for everyone:* it would change the source's licence for a need only the
publisher has. *Submitting every merge:* a review is for a version people should have. *Releasing by hand after approval:* one more
step with nothing left to decide.

**Consequences.** A contribution without a signed CLA cannot be in the iOS app. This is the owner's decision and not legal advice.
`submit-ios.yml` submits nothing while the listing lacks what App Review asks for ([release-ios.md](../runbooks/release-ios.md)). What the
app itself still lacks for a review is in [entry-shell-account.md](../design/entry-shell-account.md) and TD-005.
