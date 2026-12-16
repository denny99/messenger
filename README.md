<!--
SPDX-FileCopyrightText: 2019-Present Christian Kußowski
SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
SPDX-FileCopyrightText: 2026-Present Denny Preis

SPDX-License-Identifier: AGPL-3.0-or-later
-->

# Omnigram

*One Messenger To Rule Them All.*

A personal fork of [FluffyChat](https://github.com/krille-chan/fluffychat) by Christian Kußowski and contributors.

FluffyChat is a great Matrix client. This fork bends it towards one specific idea: **one chat per person, no matter
which network they write on.** WhatsApp, Signal, Telegram, Discord, Google Chat, Steam, e-mail and TeamSpeak come
in through [mautrix](https://github.com/mautrix)-style bridges on your own Matrix server, and the app puts them
back together around the people.

It is opinionated: iOS and macOS are the main platforms, and many features assume your own Matrix server with the
bridges in [`server/`](server/README.md). To run it with your own server and identifiers, see
[docs/BUILD_YOUR_OWN.md](docs/BUILD_YOUR_OWN.md). The texts this fork adds come in English and German; other
languages show them in English.

**This is not FluffyChat and not affiliated with it.** For everything that is not listed below (the Matrix client
itself, installation, translations, community, bug reports about the base app) please go to the original:

- Code and issues: https://github.com/krille-chan/fluffychat
- Website and downloads: https://fluffychat.im
- Translate: https://hosted.weblate.org/projects/fluffychat/
- Community: https://matrix.to/#/#fluffy-space:matrix.org
- Support the original developer: https://de.liberapay.com/KrilleChritzelius

## What this fork changes

### One chat per person

- **Person chat** replaces the single-room chat: all rooms of one person (across networks and bridges) show as one
  conversation, each message marked with its network.
- **Channel picker in the composer** decides which network a message goes out on; networks without a chat yet show
  as faded logos and start one on demand.
- **Contact card** above the chat: networks, phone numbers and e-mail addresses (merged with the device address
  book), online status, "last seen", the Steam game being played, and media and files from all of the person's chats.
- **Contacts tab** with filters per network; start chats by phone number (WhatsApp) or e-mail address (mail bridge),
  Steam friends without a chat included.
- Calls and SMS through the phone from the chat header (iPhone, Android).

### Networks and bridges

- **Connect networks in the app** through the bridges' provisioning API, with readable login texts; a bridge
  health view for debugging.
- Additional networks beyond the usual mautrix bridges: **Steam**, **TeamSpeak**, **e-mail / Gmail** (mail
  cards with "view e-mail", drafts into the mailbox, leaving a chat moves its mails to the trash) and **Zuhause**,
  a Home Assistant bridge.
- **E-mail like a chat:** the first line of a new mail is its subject, a reply needs none. With several own
  mailboxes a button next to the channel picker chooses the one to send from (a reply always goes from the
  mailbox the mail came to). A signature per mailbox, and a setting that moves mails read in the app to the
  mailbox's trash.
- **Claude Code sessions as chats:** with the bridge [mautrix-claudecode](https://github.com/denny99/mautrix-claudecode)
  (its own repository) and its Claude Code mod, every local Claude Code session is a chat; a reply there becomes the
  next prompt. Each session stays a separate chat with a Claude Code badge.
- Bridge bots and puppets stay out of the way: no notifications for their invites, not counted as unverified devices
  or members, bot chats only shown while unread.
- Display names without network suffixes like "(WA)" or "(Signal)".

### Messaging

- Message menu on long press, like WhatsApp, Signal and Telegram, instead of tap-to-select.
- **Schedule send** (MSC4140 delayed events), **delete after read**, and disappearing messages per person across all
  networks that support it.
- Sent and read ticks on own messages; online status queried from the server.
- Forwarded WhatsApp messages carry a translated "Forwarded" header instead of the bridge's English marker.
- **"An Claude"**: hand a message to Claude; it lands in an inbox the MCP server below can read, and a Claude Code
  session opens with the message prefilled.
- Default sticker packs (Claude, deltastone, Fluent Emoji 3D, Noto Animated Emoji), uploaded once per account into a
  hidden private room and offered in the sticker picker like any other Matrix image pack (MSC2545).

### Sharing and looks

- **Share into a person:** "Share with …" offers people and groups like the chat list, contacts without a chat
  included. Share extensions on iPhone and Mac; the iPhone also suggests people in the system share sheet.
- **Seasonal look:** animated scenes as chat background and an app icon that follows the season (iPhone, Dock).
  Each chat can have its own background.
- **Birthdays** from the address book: a party hat on the avatar, a suggested greeting and effects in the chat.

### Chat list

- Network logos on avatars and as a stack per person; previews skip bridge noise such as "chat opened" events.
- Swipe for read, archive and delete; archive and delete instead of "leave" in the context menu.
- Search also finds contacts that have no chat yet.

### Notifications

- **iPhone push through your own Sygnal**, without Firebase.
- **Decrypted on the device**: the notification service extension shows sender and text. It fetches room keys that
  arrived after the message itself and decrypts them with [vodozemac](https://github.com/matrix-org/vodozemac)
  in a small Rust library (`ios/NotificationCrypto`).
- Reply and mark as read straight from the notification.
- App badge counts unread chats only: spaces, archived chats and old bridge invites do not count, muted chats
  only with a mention.
- Muted chats send no push at all. iOS shows every push that reaches the phone (hiding one needs an entitlement
  Apple grants on request), so the app sets no push rules that would wake the phone for them.

### macOS

- Dock badge and an app icon menu (mark all read, unread chats).
- **MCP server for Claude** (local, off by default, token protected): list and read chats, find contacts, send
  messages, mark as read, and the "An Claude" inbox. Claude also sees images from chats; PDFs and other files
  are saved to `~/Downloads/Omnigram`.

### Android

Android builds and starts, but gets less testing than iPhone and Mac.

- Address book, birthdays, connecting networks and calls/SMS work as on the iPhone.
- Push goes through [UnifiedPush](https://unifiedpush.org) with a distributor app such as ntfy; there is no Firebase
  in the build.
- Not there yet: the seasonal app icon and the unread count on the icon.

### Server

[`server/`](server/README.md) (German) describes the Synapse, Sygnal and bridge setup this app expects, including
the patches applied to the upstream bridges and the bridges written for this fork.

## Building

> [!IMPORTANT]
> The app identifier (`com.deltastone.chat-dev`), the Apple team, the App Group and the push settings committed
> here belong to deltastone. **They only work for local developer builds by Denny and other deltastone
> developers.** Everyone else has to register their own identifiers and run their own push gateway first:
> **[docs/BUILD_YOUR_OWN.md](docs/BUILD_YOUR_OWN.md)**.

As for FluffyChat (see its README), plus:

- Flutter through [fvm](https://fvm.app) (`.fvmrc`).
- For the iPhone build, Rust with the iOS targets: the build compiles `ios/NotificationCrypto` for the notification
  service extension.
- For the Android build, the Android SDK, a JDK (17 or 21) and Rust through rustup; the build adds the Android targets
  itself: `fvm flutter build apk --debug --target-platform android-arm64`. The application ID is
  `com.deltastone.chat_dev`, because Android allows no hyphen there.

## License and credits

Like FluffyChat, this fork is licensed under the [GNU Affero General Public License v3.0 or later](LICENSE).
All credit for the client this is built on goes to Christian Kußowski and the FluffyChat contributors, to
[Fabiyamada](https://github.com/fabiyamada) for the original artwork, to all FluffyChat translators, and to the
Matrix Foundation for the [emoji translations](https://github.com/matrix-org/matrix-spec/blob/main/data-definitions/sas-emoji.json)
used for emoji verification (Apache 2.0).

Bundled sticker packs:

- Fluent Emoji © Microsoft, MIT License
- Noto Animated Emoji by Google, CC BY 4.0
