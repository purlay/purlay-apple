# Release the iPhone and iPad app

An `ios/vX.Y.Z` tag on a commit that passed CI on main becomes a signed build in TestFlight (`release-ios.yml`). Once the owner has
tried it, the same build goes to App Review (`submit-ios.yml`) and goes live by itself when Apple approves it
([ADR 0013](../decisions/0013-the-app-store-build-has-its-own-licence.md)). The owner approves the `release` environment for each
of the two runs. Background: [releasing.md](../development/releasing.md).

## Before tagging

1. **The version and its notes,** in one pull request `chore(ios): release X.Y.Z`: `scripts/version ship ios`.
2. **Merge it, and wait for main's CI run to be green,** its simulator tests included.
3. **Rehearse:** `gh workflow run release-ios.yml --ref main`, then approve the environment. It archives, signs and checks the
   package, and uploads nothing.

## To TestFlight

```sh
git switch main && git pull
git tag ios/vX.Y.Z && git push origin ios/vX.Y.Z
```

Approve the environment on the run. Apple then processes the build, and it appears in the TestFlight app. Try it on an iPhone and an
iPad: sign in, send a message, receive a notification, open a project, delete the test account.

**Who gets it:** the people in the `release` environment's secret `TESTFLIGHT_TESTERS`, one address on a line. Each must be a user of the
team in App Store Connect (Users and Access), with the same address. After a change to the list: `gh workflow run invite-testers.yml`,
then approve the environment. Apple emails each invitation, and every later build reaches them by itself.

## To App Review

1. **The listing.** Its texts, copyright line, categories, age rating and content rights are in `Apps/iOS/Store/listing.json`: change them there, in a
   pull request, then `scripts/app-store listing X.Y.Z` writes them to the version's page. `scripts/app-store ready X.Y.Z` names
   everything the API can see that a review would refuse: texts, screenshots, the privacy and support addresses, the age rating,
   the content rights answer, the reviewer's contact, notes and demo account. The EU trader status is checked by hand,
   and so are the privacy answers, which are in [privacy-answers.md](../../Apps/iOS/Store/privacy-answers.md).
   - **Pictures:** `scripts/app-store pictures X.Y.Z FOLDER` replaces them with `FOLDER/<language>/iphone|ipad/*.png`, in the order of
     their names. iPhone 1320 × 2868, iPad 2064 × 2752 or on its side, without transparency.
   - **For the reviewer:** the notes are in `Apps/iOS/Store/review-notes.txt`. The contact and the demo account are not in the
     repository: write them in a JSON file (`contactFirstName`, `contactLastName`, `contactPhone`, `contactEmail`, `demoAccountName`,
     `demoAccountPassword`) that only you can read, run `scripts/app-store review X.Y.Z FILE`, and delete the file.
2. **The demo account** signs in without an invitation or a second factor, and its workspace has channels, messages and a project.
   The server stays up during the review.
3. **Submit:** `gh workflow run submit-ios.yml --ref ios/vX.Y.Z`, then approve the environment. It submits nothing while something
   is missing.

To run `scripts/app-store` on a Mac, set `APP_STORE_KEY`, `APP_STORE_KEY_ID` and `APP_STORE_ISSUER_ID` as the script's header says; the
key is in the signing image ([signing-credentials.md](signing-credentials.md)).

## When it goes wrong

- **The gate refuses the commit:** as for the Mac ([release-macos.md](release-macos.md#when-it-goes-wrong)).
- **The upload is refused:** the run's log has Apple's reason. A build number is accepted once, so a second try of a build Apple
  already has needs a new commit, and so a new version and tag.
- **Apple rejects the version:** read the message in App Store Connect → App Review. A listing problem: correct it and run
  `submit-ios.yml` again for the same tag. A problem in the app: fix it on main and release the next version. Answer the
  reviewer in the same thread, and never submit the same build unchanged.
- **A submitted version has a bug:** App Store Connect → the version → *Remove from review*, then release the next version.
- **An urgent fix for people who already have the app:** ask for an expedited review at developer.apple.com/contact/app-store. Apple
  grants it for real emergencies; asking without one makes the next request weaker.
