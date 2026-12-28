# Changelog

User-facing changes to Purlay for macOS. Releases require macOS 26 or later.

## [0.5.0] — Unreleased

### New

- **Report a message or a person.** Choose Report… from the menu of somebody else's message, or from their profile. You pick what
  is wrong, can add a note, and see who will read it before you send it.
- **Block a person** from the same two places. You no longer see what they write, and neither of you can write to the other in a
  direct message. They are not told. Settings ▸ Account & Sessions lists the people you blocked, with Unblock.
- A message with a word your workspace does not allow says which word, and Edit gives you its text back to change. A new channel's
  name or topic says it too.
- Owners and admins see in Inbox ▸ Updates when somebody reports a message or a person, and open the reports in the browser from there.

### Fixed

- In Turkish, the reaction picker names its groups of emoji in Turkish.
- In Turkish, a reminder or a scheduled message that fails says why in Turkish.
- Search finds work items again, and no longer shows a project as an item that does not open.
- A message that could not be sent because you had blocked the person can be sent again once you unblock them.
- A scheduled message with a word your workspace does not allow says that this is why it was not sent.

## [0.4.0] — 2026-12-23

**Coming from 0.3.1 or earlier? Download this version once by hand:** those versions cannot install it as an update. Later
versions arrive by themselves.

### New

- **Projects** has an Overview with each project's progress and health, My Work in four planning groups, items that are in no
  project yet, and a List and a Board in three densities. An item opens beside the page.
- Projects has **Timeline** and **Calendar** views as well; Board columns take a
  work-in-progress limit (soft or hard) from their menu; items carry a start day; My Work shows what you finished lately;
  the List sorts by several columns and picks its fields.
- **Quiet Hours** in Settings ▸ Notifications, kept by the server for every device.
- The sidebar's places are Inbox, Search, Mentions and Saved, then Open Questions, Drafts, Reminders and Scheduled. ⌘K finds
  projects by name and work items by key. Projects has its own toolbar and title, and Go ▸ Chat returns.
- VoiceOver can press every sidebar place.
- **A new look.** The sidebar starts with your workspace, the Chat and Projects switch and the search field (⌘K), and ends with
  your account. The conversation and its message box stand a tone apart, actions appear on the message under the pointer, and a
  work item's key in a message, such as PRJ-12, opens the item.
- **Workspace Time Zone setting** in Workspace Settings.
- **Forward a message** to another channel or conversation, with a note if you want one, from its menu. It is sent as your
  own message with the original's link, as the web app does.
- **Share…** a message's link from its menu.
- **Edit history.** Click a message's "edited" mark, or choose Show Edit History from its menu, to read what it said before.
- **Add People…** in a channel's members, for the workspace's people who are not in it yet.
- **Devices.** Settings → Account & Sessions lists where your account is signed in, this Mac first, and signs another device
  out.
- **Emoji by name** in the message box: type a colon and two letters (`:rocket`, `:teşekkür`) and choose from the list with
  Return or Tab.
- **Others see you typing** in a channel, as they do from the web app.
- **Reply from a notification.** A conversation's notification has a Reply field; what you type is sent without opening the
  app, even when the reply is what starts it. If it cannot be sent, it waits in the conversation's message box, after anything
  you had already written there.
- **Shortcuts, Spotlight and Siri:** Open Inbox, Open Conversation, Send a Message, Start Deep Work and End Deep Work, in
  English and Turkish. Send a Message asks you before it sends.
- **Handoff:** the conversation in front can be picked up in a browser on your other devices.

### Improved

- Purlay has a new logo, in deeper blues.
- The smallest window is 780 × 600, and the sidebar folds while the inspector needs the room. A channel's controls live
  in the toolbar only. The settings window is called Settings, with one Settings… menu item.
- "Focus" is called Deep Work everywhere.
- The workspace at the head of the sidebar and your account at its foot are one pair of finely edged cards, a tone lighter than
  the sidebar. The workspace shows its mark, its name and your role, and says Reconnecting, Offline or Deep Work only while that
  is so; its menu shows each workspace's mark with its unread count. The Chat and Projects switch and the search field between
  them are quiet, edgeless wells. The toolbar offers its own workspace switcher only while the sidebar is hidden.
- Switching between Chat and Projects, and from one channel to the next, no longer stutters: the new page fades in while it is
  being built.
- A message under the pointer has half as much room again round it, on all four sides.
- Saved Messages, Drafts, Reminders, Scheduled and Pinned Messages say their name once, in the window's title, with Refresh in
  the toolbar.
- Sign Out asks first, from the Purlay menu and from the account menu.
- Empty and failed pages use the same title case throughout; Scheduled and Reminders show one clear failure, with Try Again,
  instead of an empty list beside it.
- Pictures in conversations are decoded at the size they are shown, off the main thread, and a picture that scrolled away
  loads again instead of showing as a file.
- Quick Look opens the file you chose at once, without waiting for the message's other files.
- Turkish names a thread "Konu" and Deep Work "Odak Modu", as the iPhone and iPad app does; a channel's topic is its
  "Açıklama".

### Fixed

- The toolbar's New and Deep Work buttons are the system's own: round instead of upright ovals, with symbols the
  size of the others', and dimmed with the window.
- In Turkish, a question or an incident that is open says "Açık"; it said "Aç", as a button does.
- A channel's name no longer shows its hash twice at the top of the conversation and in the channel's details.
- Message search's opening words are in the middle of the panel, and a row's actions are three dots with no arrow beside them.
- Turkish speaks to you formally ("siz") throughout.
- A session the server ends, or one that expires, no longer removes a newer sign-in another workspace kept meanwhile: only
  its own entry leaves the Keychain.
- After going to a search result, the conversation can return to the present (**Jump to Present**), new messages reach it
  again, and it is marked read again.
- A code block in an edited message no longer keeps showing the code it had before the edit.
- The Deep Work bar goes away when Deep Work ends, instead of staying at "0 min left".
- Moving through the sidebar with the arrow keys no longer moves the keyboard into the message box at each channel.
- A Dock menu item opens the main window if it was closed.
- VoiceOver reads who wrote a message and when for every message in a run, says which Inbox rows are unread, and reaches the
  incident bar's button.
- During a server rollout, message search and Chat notifications close cleanly when a server node cannot serve them.
  The session and Updates stay available.
- Threads, Saved Messages, Open Questions, Scheduled Messages, Reminders and Pins close the same way when a server node does not
  serve them, and reminders already set on this Mac still go off.
- When a server node cannot take a change to a saved message, a pin or a bookmark, the change is undone in place instead of
  being lost; read receipts already confirmed, scheduled edits and reminders are kept, and only the thread acted on closes.
- An open thread stays readable when a server node cannot load or change whether you follow it, and the setting is read again
  once it can be; a refused unsubscribe pauses Chat on that connection instead of retrying, and the sidebar does not keep
  asking for a group route that is not served.
- Keep saved messages and the Add Bookmark form open when their Chat action is temporarily unavailable during a rollout.
- The Schedule and Remind Me sheets stay open, with what you set, and say the action is temporarily unavailable instead of
  failing; a scheduled message being edited keeps its changes through a refresh.

### Security

- The part of Purlay that installs updates is newer and handles a damaged update more strictly (Sparkle 2.11.1).

## [0.3.1] — 2026-11-27

### Improved

- The app's icon is the new Purlay mark, in the same rounded square as before.

### Fixed

- Sign-out holds queued messages. They resume if the server refuses sign-out and are discarded when the session ends.
- A person at the keyboard no longer shows as away to everyone five minutes after connecting: the app now tells the server when you use it.
- A workspace whose server has chat turned off, or whose channels are briefly not served during a rollout, opens instead of failing. It offers the workspace's profile, members, invitations and data pages in the browser, hides the chat menus, and says chat is off when a conversation link is opened.

## [0.3.0] — 2026-11-24

### New

- **Edit your profile in the app.** Settings → Profile now changes your name, title, status (with an emoji and an end time) and time zone, and saves them to the server. A name that comes from GitHub stays read-only.
- **Send Now** for a scheduled message, from its menu in Scheduled.
- **Open incidents** show as a warning mark in the sidebar and as a bar above the conversation, with the level (SEV1–SEV4), its state and a way to the browser.
- The member list shows each person's title and status emoji, and marks guests.
- **Workspace switcher.** The workspace at the top of the sidebar has its own mark (its picture, or its initials on a colour of its own), your role under its name, a hover state, and a checked list of your workspaces with what is waiting in each. ⌘1 to ⌘9 in the Go menu switch between them.
- **Person card.** Click a name or avatar in a conversation to see their title, status, the time where they are, and a Message button.
- **Slash commands** in the message box: `/me`, `/shrug`, `/mute`, `/unmute`, `/star`, `/unstar`, `/invite @handle`, `/leave`, `/deepwork` and `/search`, with a list that follows what you type. `//text` sends a message that starts with a slash.
- **Colour in code blocks** and in `diff` blocks, for the languages people paste most.
- **Liquid Glass can be turned off** in Settings → Appearance: controls, lists and buttons the app draws become solid. Reduce Transparency always wins.
- A calm launch screen, with the app icon breathing and no sign-in page, while a kept session is restored.

### Improved

- The app speaks the server 0.8.0 contract.
- **Sign-in is only at purlay.app.** The app no longer asks for a server address: it opens straight to the sign-in page, and "Use Another Server", "Choose Another Server" and "Add Server…" are gone. A workspace of another server kept by an earlier version is not opened, and a `purlay://` link to another server is refused. Workspaces of your account still switch from the toolbar.
- The sign-in page now shows the notice of why you are signed out (an ended or expired session) above the button, and says that this Mac stays signed in until you sign out.
- Reminders, Scheduled, Saved and Drafts are pages of the window, like Inbox, not sheets over it.
- Every filter and tab row (Inbox, Open Topics, Issues, Saved, channel details) is one control: a track with a raised, sliding pill.
- The sidebar's destinations line up with the channels below them, the workspace and account switchers have a border at rest, the search box answers the pointer, and action buttons such as Resolve look like buttons.
- A message under the pointer has the same room above and below it; the emoji picker's cells are squares.
- An update nobody did, or whose person is gone, shows its module's symbol instead of a question mark, and a module this app has no screen for is named with a capital.
- The "could not load" notice of a channel sits lower in the window instead of against its top edge.

### Fixed

- The Dock badge was never shown if the notification permission had been given before the app asked for badges; the app now asks again, and Settings → Notifications has a button to ask for notifications before the first one arrives.
- Opening the app behind another one no longer announces the mentions that were already waiting.
- A workspace remembered from an earlier run that you are no longer in no longer leaves an empty window: the app opens the last one you used, or the first.
- Settings → Notifications says when macOS has notifications or the Dock badge turned off for Purlay (which silences both) and opens System Settings for it; the app now asks for the badge permission too.
- In the dark theme the buttons that appear over a message are readable again (they took the brand blue on dark glass), and the keyboard ring is a neutral grey instead of an unrelated blue.
- A session that ended while the app was away is found when you return to it, not at the next refused request; one that ends within three days is announced once, so the end is not a surprise.
- Picture and avatar fade-ins respect Reduce Motion.
- Search, the jump palette and the list sheets (Pins, Reminders, Scheduled, Saved, Drafts, Shortcuts, Browse Channels) now close when you press anywhere outside them, including the sidebar and the toolbar, or when the window loses the keyboard, instead of only with Escape.

## [0.2.1] — 2026-11-10

The whole app in Turkish, a calmer sidebar, and a round of fixes for the things a team meets every day.

### New

- **Turkish.** Every screen, menu and message of the app is now in Turkish when your Mac is set to it, worded as the web client words it. English stays the default.
- **Keyboard.** Start typing anywhere in the conversation and the message box takes the keyboard, with what you typed. Escape from a thread or an edit puts you back in the box. **Focus Message Box** (⌘L), **Add Reaction…** (⇧⌘E) and **Resolve Thread** (⇧⌘R) are in the Message menu.

### Improved

- A calmer sidebar: its pages are lines of the sidebar, in regular weight and the system's row height, with a quiet fill for the one that is open and the accent only on its symbol.
- A workspace with no channels says so and offers Browse Channels and New Conversation, instead of "No matching channels".
- Names and channels sort in your language's order everywhere (Çağlar before Zeynep), and singular counts read right ("1 reply").
- Drafts are tracked as they change, so typing a long message no longer makes the sidebar read every channel's draft again.
- Deleting an issue, a message that could not be sent, or a saved search now asks first.
- The window can no longer be made narrower than a message and its box need.
- VoiceOver reaches the reactions, files, thread button and edit box of a message, and the buttons of a message that could not be sent.

### Fixed

- A channel or thread that could not be loaded no longer shows a loading placeholder for ever: it says so and offers Try Again.
- A sheet left open when a session ended (Saved Messages, Pins, Search, Drafts) no longer opens by itself the next time you sign in.
- New Issue no longer shares its shortcut with Open Conversation in New Window.

## [0.2.0] — 2026-11-10

Requires a Purlay server 0.5.0 or later (0.6.1 is current).

### New

- **Channel bookmarks.** Keep links at hand under the channel header, add them from the Channel menu or Channel Details, and remove them from the context menu.
- **Mark Unread and Mark All as Read.** Mark a conversation unread from any message, or catch up on every channel at once from the Go menu (⇧⎋).
- **Announcement channels.** In channels where only owners and admins post, everyone else sees a clear note in place of the composer and can still reply in threads.
- **Questions and decisions.** Mark a thread as a question, accept a reply as its answer, assign it, and record a decision with a link. Open Topics can show unanswered questions or those assigned to you.
- **Search filters and saved searches.** Filter by thread status, code or files, marked questions, repository and dates; save searches with a name, then run, rename or delete them.
- **Reaction limit.** You can put at most three different reactions on one message; Purlay says so instead of sending a fourth, and removing one makes room.
- **GitHub work and webhooks.** Issues and pull requests linked to a thread appear as chips, and messages posted by incoming webhooks show the hook's name.
- **Issues.** A native page for the workspace's issues: open and done lists, make an issue with details, give it to somebody, finish or reopen it, and delete it. Search also finds issues. It appears where the server runs the issues module.
- **Inbox updates.** A new Updates tab lists what the workspace's other modules tell you, such as an issue assigned to you, with a count of what waits. Opening one reads it and takes you to the issue.
- **Groups that follow you.** The groups in your sidebar are now kept by the server, so every Mac and the web show the same ones, and a folded group stays folded. Groups you made on this Mac are sent to the server once.
- **Set Yourself Away.** Say you are away from the account menu; people who are away no longer show as available.
- **Link previews.** A link in a message shows a card with the page's title, description and real host. Cards are fetched by your server, and a picture is shown only when your server serves it.
- **Workspaces without chat.** A workspace whose server does not run chat now says so, and offers the browser, instead of showing an empty window.

### Improved

- Clear guidance when your server requires two-step verification, and a warning when a workspace you belong to is scheduled for deletion.
- Settings explains where your display name comes from and how to change it.
- A server older than 0.5.0 is now named as too old at sign-in instead of failing later.
- Sign-in methods added by newer servers, such as Google, no longer stop the handshake.

## [0.1.1] — 2026-10-28

A more native Mac experience, with built-in updates and clearer ways to catch up.

- **Apple Silicon only.** This release requires an M-series Mac. Intel builds are no longer provided.
- **Upgrading from 0.1.0:** download and install 0.1.1 manually once. Version 0.1.0 does not include the updater; subsequent releases can be installed through Purlay.
- Download the ZIP from the release page, extract it and move Purlay.app to Applications. A compatible Purlay server is required.

### New

- **Built-in updates.** Check for updates from the Purlay menu and choose automatic checks in Settings. Sparkle verifies the update feed, release notes and downloaded app before installation.
- **Inbox filters.** Switch between All, Mentions, Direct Messages and Threads, alongside the unread filter. Compatible servers filter the full history; older servers filter the notifications already loaded, with Load More available.
- **More reactions.** Choose from 221 standard emoji, browse categories, search in English or Turkish, and reuse recent reactions.
- **Workspace settings.** View your profile, account details and workspace members in a native settings window. Owners and administrators get links to workspace management; invitations and role changes open in your browser. Data and history settings are reserved for owners.
- **Mac menus.** File, Message, Channel and Go menus, a useful Dock menu, and keyboard shortcuts for everyday navigation.

### Improved

- System Liquid Glass toolbar and sidebar, neutral reading surfaces, grouped message actions and clearer code blocks, attachments and links.
- Better behavior in narrow windows, with readable titles and message actions that remain inside the visible area.
- Opaque, outlined controls when Reduce Transparency or Increase Contrast is enabled, plus support for Reduce Motion.
- Server compatibility checks and capability detection, including older handshake responses.

### Fixed

- Loading older history no longer hides messages received while the request is in flight.
- Changing Inbox filters discards stale results, and Mark All Read affects only the notifications visible in the current filter.
- Sign Out Everywhere now asks for confirmation.

## [0.1.0] — 2026-10-27

First public release of the native macOS client.

- Channels, direct conversations, threads, reactions and attachments.
- Inbox, saved messages, drafts, channel members and file browsing.
- Search, keyboard navigation, notifications and Deep Work.
- Developer ID signing and Apple notarization.

[0.1.1]: https://github.com/purlay/purlay-macos/releases/tag/v0.1.1
[0.1.0]: https://github.com/purlay/purlay-macos/releases/tag/v0.1.0
