# Move installed Macs to the stable update feed

Installed Macs read their updates from the address in `Config/macOS.xcconfig` (`PURLAY_UPDATE_FEED_URL`). Today that is a GitHub
releases address in another repository (purlay-macos, whose 0.3.1 still reads it), so releases published here do not reach them (TD-019). The owner approved the stable
feed **`https://updates.purlay.app/macos/appcast.xml`**, served by this repository's GitHub Pages (decision D2). The release
workflow already deploys the appcast there once `Config/macOS.xcconfig` names it, and fails a release whose built app reads any
other feed.

Do the steps in this order: each makes the next safe, and no Mac is ever pointed at an address that does not answer.

**Status (2026-11-28):** step 1.3 (Pages from GitHub Actions, custom domain `updates.purlay.app`) and step 1.4 (the
`macos/v*` tag pattern on `github-pages`) are done. Owed by the owner: the domain verification (1.1), the `CNAME` at
Cloudflare (1.2), *Enforce HTTPS* once the certificate is issued, and the release secrets in the `release` environment
([release-macos.md](release-macos.md)).

## 1. The address (the owner)

1. **Verify the domain for the organisation** so nobody else can claim it on Pages: organisation Settings → Pages → *Add a
   domain* → `updates.purlay.app`; add the TXT record GitHub shows at the DNS host of purlay.app; *Verify*.
2. **The DNS record:** a `CNAME` from `updates.purlay.app` to `purlay.github.io.` at the DNS host.
   Check: `dig +short CNAME updates.purlay.app` prints `purlay.github.io.`
3. **Pages for this repository:** repository Settings → Pages → *Source: GitHub Actions*; *Custom domain:* `updates.purlay.app`;
   wait for the certificate, then tick *Enforce HTTPS*.
4. The `github-pages` environment that Pages creates accepts deployments from `macos/v*` tags: Settings → Environments →
   github-pages → *Deployment branches and tags* → add the tag pattern `macos/v*`.

## 2. The first release that serves the feed (here)

1. A pull request `build(macos): read updates from the stable feed` changes one line in `Config/macOS.xcconfig`:
   `PURLAY_UPDATE_FEED_URL = https:/$()/updates.purlay.app/macos/appcast.xml`, and adds its line to the changelog
   (`scripts/version set macos`). `scripts/ci/feed-url` then prints `pages_path=macos/appcast.xml`.
2. Release it ([release-macos.md](release-macos.md)). The `feed` job deploys the appcast and fails unless
   `https://updates.purlay.app/macos/appcast.xml` offers that version. Check by hand:
   `curl -s https://updates.purlay.app/macos/appcast.xml | grep shortVersionString`.

## 3. Macs with 0.3.1 or earlier

They cannot be moved by an update. The feed they read, in purlay-macos, answers 404, and the private key their app trusts was not found
([rotate-sparkle-key.md](rotate-sparkle-key.md)). Their owners download 0.4.0 once from this repository's releases; it reads the
stable feed, and every later version reaches them by itself. Say so at the top of 0.4.0's release notes.

## Afterwards

- Delete TD-019 and the warning in [release-macos.md](release-macos.md).
- The feed is now part of every release: a broken one is fixed as in [rollback-mac-release.md](rollback-mac-release.md#a-bad-appcast).
