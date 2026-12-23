# App Privacy answers

App Store Connect asks these under App Privacy, and its API cannot set them. They follow the app's privacy manifest
(`PrivacyInfo.xcprivacy`): a change to one changes the other, in the same pull request.

**Do you or your third-party partners collect data from this app?** Yes.

| Data type | What it is in Purlay | Purpose | Linked to the person | Used for tracking |
|---|---|---|---|---|
| Name | The profile's name | App Functionality | Yes | No |
| Email Address | The address a person signs in with | App Functionality | Yes | No |
| Emails or Text Messages | Messages in channels, threads and direct messages | App Functionality | Yes | No |
| Photos or Videos | Pictures and videos a person attaches or sets as their picture | App Functionality | Yes | No |
| Other User Content | Files, projects, items, comments, reports, and the searches a person chooses to save | App Functionality | Yes | No |
| User ID | The account's identifier and username | App Functionality | Yes | No |
| Device ID | The address Apple gives the device for notifications | App Functionality | Yes | No |

Nothing else is collected: no location, contacts, browsing history, record of searches made, purchases, usage data, diagnostics or
advertising data. The app holds no analytics, advertising or crash-reporting code.

**Privacy policy:** `https://purlay.app/privacy/`.
