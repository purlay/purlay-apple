# Changelog

Changes a person notices in Purlay for iPhone and iPad. Requires iOS 18 or later. A version's section is written as its changes
land, headed "Unreleased" until it ships (`scripts/ci/changelog-versions` requires a section for the version
`Config/iOS.xcconfig` states).

## [0.1.0] — Unreleased

- Speaks server `0.16.0`. Projects gain **Timeline** (Day, Week, Month and Quarter, a today line, a No Dates tray, drag or
  menu to move a bar, Set Dates…, Undo) and **Calendar** (Month and Week on iPad, an agenda on iPhone, quick add on a
  day, drag a chip to another day, Undo) beside List and Board.
- Board columns can hold a work-in-progress limit, soft or hard; a full hard column refuses a card, and says why. Items
  carry a start day, set when you create one. My Work shows what you finished lately. Blocked items say so.
- The List sorts by several columns, picks its fields and row density, and keeps the title readable at any width.
- Projects text grows with your text size; at the largest sizes rows stack the key above the title. Every drag has a
  menu and VoiceOver alternative.
- Quiet Hours are kept by the server, so they hold on every device.
- Notifications are asked for from a card in the Inbox, not the moment you sign in. Removing a saved message can be
  undone. Switching workspace keeps the tab you are on. Reminder times say "Today at" and "Tomorrow at".
- Turkish: one name for a work item ("iş"), and menu actions read naturally ("Okunmadı Olarak İşaretle").

- Upgraded to server contract `0.10.2` and `PurlayTokens` v6: replaced legacy Issues with the shared **Projects** module (Overview KPIs & health breakdown, My Work planning buckets, No Project triage, List & 6-tone Kanban Board detail views, and work item inspector/editor).
- First-class iPadOS adaptive shell (`.sidebarAdaptable` sidebar covering Chat & Projects, `.inspector` work item & thread side panels, and hardware keyboard shortcuts `⌘K`, `⌘1–5`, `⌘N`).
- Complete Chat & Workspace parity on iPhone and iPad: edit messages with edit history, forward & share, quick Remind Me presets, full emoji reaction picker, clickable `PRJ-12` work item references, interactive person cards, channel bookmarks bar, add people & leave channel, thread follow toggle, `@mention` / `:emoji:` / `/slash` autocomplete, document file attachments, scheduled messages, Reminders/Scheduled/Drafts screens, connection status bar, `purlay://` deep linking, and Quiet Hours + Workspace Time Zone settings.
- Expanded Debug Demo mode (`PURLAY_DEMO_PREVIEW=1`) with live Projects & Chat seed data.
- Sign in through your browser, on the server's own page: the app never asks for your password, and keeps you signed in.
- English and Turkish for every sentence; the problem screens say what is wrong in words for a person and offer Try Again.
- A launch screen of the Purlay mark, which stays in place while the app connects and becomes the Welcome screen.
- Sign out on this device or everywhere from the Account menu. An offline sign-out explains that the server was not notified.
- Send text messages from the native channel feed and retry a failed send in place.
- Open joined channels from Chat and read their native message history. Load earlier messages without leaving the feed.
- Switch between workspaces from the signed-in app. Available destinations appear in iPhone tabs and the iPad sidebar.
- The app's icon is the Purlay mark.
- The sign-in and loading screens scroll at the largest text sizes.
- Turkish speaks to you formally ("siz"), as the web does, and two-step verification has the web's name in both languages.
- A server's update requirement for iPhone and iPad is the one the app follows; the Mac's no longer applies to it.
- The signed-in screens rest on the system's own navigation bar over a soft wash of Purlay's blue; lists scroll under it
  without being cut.
- The channel list has a search field at the top of the list, out of the way once you scroll, that finds a channel whatever the case or the accents ("urun"
  finds "ürün-geliştirme"), and filters under it: All, Unread, Mentions, DMs and Channels.
- Search answers as you type, narrows by channel, person and time, marks the words it found, and reads the next page as you
  reach the end.
- The workspace drawer opens and closes in one movement and follows your finger as you swipe it shut; VoiceOver reaches
  everything in it.
- A notice reads over whatever is under it, and the same notice said twice is shown once.
- At the largest text sizes a channel's name takes two lines with its time and counts under it, and Inbox, Topics, Saved
  and Search put the sender above the channel and the time (long names are still cut short there).
- A message opened from Search, Saved, Inbox, Topics or the pins is shown where it was opened from, in the middle of the
  screen; Back returns to that list, and Jump to Latest brings the channel to its newest message.
- The top bar holds the workspaces (☰) on the left and your account on the right; New Message and New Channel start from
  the round button in the bottom corner. The tab bar keeps its five tabs while a list scrolls.
- In the channel list the time stays on a row's first line and the counts and incident marks under it are one size.
- Jump to Latest floats over the messages, clear of the composer; a mention is shown in Purlay's blue; resolving a thread
  is a named button under its question.
- Search says when fewer than three letters are typed, and a past search shows the filters it was made with.
- Previews in Inbox, Topics and Saved read as plain words, without a list's dashes and boxes.
- New Channel, New Message and New Workspace are read against their own ground, not through to the list under them.
- A new workspace's address keeps Turkish letters ("Çağ Üretim" gives "cag-uretim").
- On iPad the app uses the system's sidebar: Inbox, Topics, Saved and Search on top, the channels under them in their
  sections with their counts, the workspace and New Message at its head and your account at its foot, and the chosen
  channel or page beside it at full width. Collapsed, the sidebar becomes the bar on top; you can arrange it, and a
  narrow window is the iPhone's layout.
- Turkish names a thread "Konu" and Deep Work "Odak Modu", on iPhone, iPad and the Mac; a channel's topic is its
  "Açıklama".
- A reply sent in a thread shows as sent while the thread is open, and its count in the channel goes up at once; it used to
  stay "Sending…" until the thread was opened again.
- A thread's title says "Thread" over its channel and the day it was started.
- New Channel says at once when a name is taken, and points out a channel whose name differs only by Turkish letters
  ("urun-gelistirme" next to "ürün-geliştirme").
- On iPhone the Projects tab says its name in the bar, New Project is offered once, and the project health counts have the
  page's whole width. While projects are read, their cards' places are shown and the projects fade into them.
- The workspace drawer's New Workspace mark is seen on the light ground, and Turkish calls Scheduled Sends "Zamanlanmış", which
  the iPad's sidebar shows whole.
- Inbox keeps Unread Only and Mark All as Read on one line, so the first message sits higher.
- Pinned messages are dated by when they were sent, as in the channel.
- At the largest text sizes the workspace drawer, the account sheet, the incident banner, GitHub cards and the channel
  list's counts are read whole instead of cut or broken mid-word, and Search always shows its field.
- GitHub cards say what happened in your language ("açıldı", "birleştirildi", "3 commit").
- At the largest text sizes the search bar and its Close button keep the size of the bar's other controls; the results
  are still read at the size you chose.
- Notices on the iPhone from the server's pushes, asked for once you are in a workspace; one about a conversation has a
  Reply action, so you can answer from the notice or from an Apple Watch that mirrors it. A reply that cannot be sent
  waits in that conversation's box. Tapping a notice opens its conversation, in its workspace.
- Account opens the privacy policy, terms and support page your server publishes; a row your server gives no address for is
  not shown.
