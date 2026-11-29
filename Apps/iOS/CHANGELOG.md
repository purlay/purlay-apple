# Changelog

Changes a person notices in Purlay for iPhone and iPad. Requires iOS 18 or later. A version's section is written as its changes
land, headed "Unreleased" until it ships (`scripts/ci/changelog-versions` requires a section for the version
`Config/iOS.xcconfig` states).

## [0.1.0] — Unreleased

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
- On iPad, Chat shows the channel list and the open channel side by side, and Inbox, Topics, Saved and Search open the
  message you choose beside their list; the tabs sit in the bar on top and stay there while a channel is open. In a narrow
  window it is the iPhone's layout.
- Turkish names a thread "Konu" and Deep Work "Odak Modu", on iPhone, iPad and the Mac; a channel's topic is its
  "Açıklama".
- A reply sent in a thread shows as sent while the thread is open, and its count in the channel goes up at once; it used to
  stay "Sending…" until the thread was opened again.
- A thread's title says "Thread" over its channel and the day it was started.
- On iPad, the row whose message is open beside Inbox, Topics, Saved or Search is marked, as the open channel is in Chat;
  the strip behind the tabs is the app's own ground in light and dark.
- New Channel says at once when a name is taken, and points out a channel whose name differs only by Turkish letters
  ("urun-gelistirme" next to "ürün-geliştirme").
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
