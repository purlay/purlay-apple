# Changelog

Changes a person notices in Purlay for iPhone and iPad. Requires iOS 18 or later. A version's section is written as its changes
land, headed "Unreleased" until it ships, under New, Improved, Fixed or Security; `scripts/version` makes the version from them.

## [0.1.0] — 2026-12-23

### New

- Sign in through your browser, on the server's own page: the app never asks for your password, and keeps you signed
  in.
- The sign-in screen names the terms you accept by signing in, and links them and the privacy policy.
- Open joined channels from Chat and read their native message history. Load earlier messages without leaving the
  feed.
- Send text messages from the native channel feed and retry a failed send in place.
- **Messages:** edit them and see what they said before, forward, share, react with any emoji, attach files, schedule,
  and be reminded; complete people, emoji and commands as you type; open a work item from its key. Person cards,
  channel bookmarks, adding people and leaving a channel, following a thread, Drafts, Quiet Hours and the workspace's
  time zone.
- **Report a message or a person:** touch and hold somebody else's message, or tap their picture, then Report. You pick
  what is wrong, can add a note, and see who will read it before you send it.
- **Block a person** from the same two places. You no longer see what they write, and neither of you can write to the
  other in a direct message. They are not told. Account ▸ Blocked People lists them, with Unblock.
- A message with a word your workspace does not allow says which word, and gives you its text back to change. A new channel's
  name or topic says it too.
- Owners and admins see in the Inbox when somebody reports a message or a person, and open the reports in the browser
  from there.
- **Projects:** an Overview with each project's health, My Work in planning groups, items in no project, List and
  Board views, and an editor for each item.
- Projects gain **Timeline** (Day, Week, Month and Quarter, a today line, a No Dates tray, drag or menu to move a bar,
  Set Dates…, Undo) and **Calendar** (Month and Week on iPad, an agenda on iPhone, quick add on a day, drag a chip to
  another day, Undo) beside List and Board.
- Board columns can hold a work-in-progress limit, soft or hard; a full hard column refuses a card, and says why.
  Items carry a start day, set when you create one. My Work shows what you finished lately. Blocked items say so.
- The List sorts by several columns, picks its fields and row density, and keeps the title readable at any width.
- **Made for iPad:** Chat and Projects in a sidebar, items and threads in a panel beside the page, and keyboard
  shortcuts (⌘K, ⌘1–5, ⌘N).
- On iPad the app uses the system's sidebar: Inbox, Topics, Saved and Search on top, the channels under them in their
  sections with their counts, the workspace and New Message at its head and your account at its foot, and the chosen
  channel or page beside it at full width. Collapsed, the sidebar becomes the bar on top; you can arrange it, and a
  narrow window is the iPhone's layout.
- Switch between workspaces from the signed-in app. Available destinations appear in iPhone tabs and the iPad sidebar.
- The top bar holds the workspaces (☰) on the left and your account on the right; New Message and New Channel start
  from the round button in the bottom corner. The tab bar keeps its five tabs while a list scrolls.
- The channel list has a search field at the top of the list, out of the way once you scroll, that finds a channel
  whatever the case or the accents ("urun" finds "ürün-geliştirme"), and filters under it: All, Unread, Mentions, DMs
  and Channels.
- Search answers as you type, narrows by channel, person and time, marks the words it found, and reads the next page
  as you reach the end.
- A message opened from Search, Saved, Inbox, Topics or the pins is shown where it was opened from, in the middle of
  the screen; Back returns to that list, and Jump to Latest brings the channel to its newest message.
- New Channel says at once when a name is taken, and points out a channel whose name differs only by Turkish letters
  ("urun-gelistirme" next to "ürün-geliştirme").
- Notices on the iPhone from the server's pushes, asked for once you are in a workspace; one about a conversation has
  a Reply action, so you can answer from the notice or from an Apple Watch that mirrors it. A reply that cannot be
  sent waits in that conversation's box. Tapping a notice opens its conversation, in its workspace.
- Quiet Hours are kept by the server, so they hold on every device.
- Sign out on this device or everywhere from the Account menu. An offline sign-out explains that the server was not
  notified.
- English and Turkish for every sentence; the problem screens say what is wrong in words for a person and offer Try
  Again.
- A launch screen of the Purlay mark, which stays in place while the app connects and becomes the Welcome screen.
- Account opens the privacy policy, terms and support page your server publishes; a row your server gives no address
  for is not shown.

### Improved

- Delete Account says what is removed and what stays before it asks for the username.
- Each field of Your Profile keeps its name once it is filled in.
- Purlay has a new logo, and the Home Screen icon has a dark and a tinted look of its own.
- A link's card opens the page in Safari's own sheet, with its address, your content blockers and Reader; the app sees nothing
  of what you do there.
- Projects text grows with your text size; at the largest sizes rows stack the key above the title. Every drag has a
  menu and VoiceOver alternative.
- Notifications are asked for from a card in the Inbox, not the moment you sign in. Removing a saved message can be
  undone. Switching workspace keeps the tab you are on. Reminder times say "Today at" and "Tomorrow at".
- Turkish: one name for a work item ("iş"), and menu actions read naturally ("Okunmadı Olarak İşaretle").
- The app's icon is the Purlay mark.
- The sign-in and loading screens scroll at the largest text sizes.
- Turkish speaks to you formally ("siz"), as the web does, and two-step verification has the web's name in both
  languages.
- The signed-in screens rest on the system's own navigation bar over a soft wash of Purlay's blue; lists scroll under
  it without being cut.
- The workspace drawer opens and closes in one movement and follows your finger as you swipe it shut; VoiceOver
  reaches everything in it.
- A notice reads over whatever is under it, and the same notice said twice is shown once.
- At the largest text sizes a channel's name takes two lines with its time and counts under it, and Inbox, Topics,
  Saved and Search put the sender above the channel and the time (long names are still cut short there).
- In the channel list the time stays on a row's first line and the counts and incident marks under it are one size.
- Jump to Latest floats over the messages, clear of the composer; a mention is shown in Purlay's blue; resolving a
  thread is a named button under its question.
- Search says when fewer than three letters are typed, and a past search shows the filters it was made with.
- Previews in Inbox, Topics and Saved read as plain words, without a list's dashes and boxes.
- New Channel, New Message and New Workspace are read against their own ground, not through to the list under them.
- A new workspace's address keeps Turkish letters ("Çağ Üretim" gives "cag-uretim").
- Turkish names a thread "Konu" and Deep Work "Odak Modu", on iPhone, iPad and the Mac; a channel's topic is its
  "Açıklama".
- A thread's title says "Thread" over its channel and the day it was started.
- On iPhone the Projects tab says its name in the bar, New Project is offered once, and the project health counts have
  the page's whole width. While projects are read, their cards' places are shown and the projects fade into them.
- The workspace drawer's New Workspace mark is seen on the light ground, and Turkish calls Scheduled Sends
  "Zamanlanmış", which the iPad's sidebar shows whole.
- Inbox keeps Unread Only and Mark All as Read on one line, so the first message sits higher.
- Pinned messages are dated by when they were sent, as in the channel.
- At the largest text sizes the workspace drawer, the account sheet, the incident banner, GitHub cards and the channel
  list's counts are read whole instead of cut or broken mid-word, and Search always shows its field.
- GitHub cards say what happened in your language ("açıldı", "birleştirildi", "3 commit").
- At the largest text sizes the search bar and its Close button keep the size of the bar's other controls; the results
  are still read at the size you chose.

### Fixed

- A message that could not be sent because you had blocked the person can be sent again once you unblock them, and any
  message that was not sent can be deleted.
- A scheduled message with a word your workspace does not allow says that this is why it was not sent.
- On iPad, VoiceOver and Switch Control reach your account at the foot of the sidebar.
- In Turkish, the reaction picker names its groups of emoji in Turkish, and the button that adds a bookmark says Ekle.
- In Turkish, a reminder or a scheduled message that fails, and a list that does not load, say why in Turkish.
- At the largest text sizes, a project item's reference and Mark as Done stand one under the other; the words broke in the middle.
- On iPhone, New Project opens its form from the Projects page; the button did nothing.
- The icons of Delete Account, Delete Item and Leave Channel are red like their words.
- On iPad, a message opened from Inbox, Open Questions, Saved, Search or another page shows its channel; the page came up blank.
- On iPad, a thread beside its channel has its own name and Close button; Close stood at the far side of the page.
- A server's update requirement for iPhone and iPad is the one the app follows; the Mac's no longer applies to it.
- A reply sent in a thread shows as sent while the thread is open, and its count in the channel goes up at once; it
  used to stay "Sending…" until the thread was opened again.
