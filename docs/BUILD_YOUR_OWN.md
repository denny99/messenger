# Building your own copy

The identifiers committed in this repository belong to deltastone's Apple developer team. **They only work for
local developer builds by Denny and other deltastone developers.** If you are anyone else, the build will not sign
with them, push will not reach you, and the notification extension will not see the app's database. Replace them
with your own as described below before your first build.

You also need your own Matrix server with the bridges and a push gateway; see [`server/README.md`](../server/README.md)
(German). This guide covers the app side and the push gateway.

One bridge lives in its own repository: [mautrix-claudecode](https://github.com/denny99/mautrix-claudecode) brings
your local Claude Code sessions in as chats (with the Claude Code mod from
[denny99/claude-plugins](https://github.com/denny99/claude-plugins)). Its README (English) covers the Synapse
registration, the setup script and the mod. The app recognises it without changes (`@claudecodebot`,
`@claudecode_…`).

## 1. What to register with Apple

In your Apple developer account (Certificates, Identifiers & Profiles):

1. **App ID** for the app, e.g. `com.example.messenger`, with the capabilities **Push Notifications**,
   **App Groups**, **Siri** and **Communication Notifications**. The last two let notifications show the sender's
   picture and let Siri read messages aloud and send replies (also in CarPlay and on AirPods); without them the
   profile does not match `ios/Runner/Runner.entitlements` and signing fails.
2. **App IDs for the two iOS extensions**, below the app's ID:
   - `com.example.messenger.NotificationService` (App Groups)
   - `com.example.messenger.Share` (App Groups)
3. **App Group**, e.g. `group.com.example.messenger`, assigned to all three App IDs.
4. **APNs certificates** for the app ID: one for production, one for development (sandbox). Export each with its
   private key as a `.pem` file for the push gateway (step 4).

## 2. Replace the identifiers in the app

| Where | Committed value | Replace with |
|---|---|---|
| `ios/Runner.xcodeproj` (Runner, `FluffyChat Share`, `Notification Service Extension` targets): Signing & Capabilities | team `E59CLLVNGE`, bundle IDs `com.deltastone.chat-dev`, `….Share`, `….NotificationService` | your team and the App IDs from step 1 |
| `macos/Runner/Configs/AppInfo.xcconfig` and the macOS Runner and `Omnigram Share` targets in Xcode | `com.deltastone.chat-dev`, team `E59CLLVNGE` | your app ID and team |
| `macos/Runner/Release.entitlements`, `macos/Runner/DebugProfile.entitlements`, `macos/Omnigram Share/Omnigram Share.entitlements`, `macos/Omnigram Share/ShareInbox.swift` | `E59CLLVNGE.com.deltastone.chat-dev` | `<your team>.<your app ID>` (on the Mac the App Group starts with the team ID) |
| `ios/Runner/Runner.entitlements`, `ios/Notification Service Extension/Notification Service Extension.entitlements`, `ios/FluffyChat Share/FluffyChat Share.entitlements` | `group.com.deltastone.chat-dev` | your App Group |
| `ios/Notification Service Extension/NotificationService.swift` | `group.com.deltastone.chat-dev` | your App Group |
| `ios/Runner/SiriConversations.swift` | `group.com.deltastone.chat-dev` | your App Group |
| `lib/utils/matrix_sdk_extensions/flutter_matrix_dart_sdk_database/builder.dart` and `cipher.dart` | `group.com.deltastone.chat-dev` | your App Group |
| `lib/config/app_config.dart` → `appId`, `pushNotificationsAppId` | `com.deltastone.chat-dev` | your app ID |
| `ios/Runner/Info.plist`, `macos/Runner/Info.plist` (URL schemes) | `com.deltastone.chat-dev`, `com.deltastone.chat-dev.uris` | your app ID |
| `lib/config/setting_keys.dart` → `pushNotificationsGatewayUrl` | `http://172.20.0.19:5000/…` (our Sygnal container) | the URL at which *your Synapse* reaches *your Sygnal* (step 4) |
| `lib/config/setting_keys.dart` → `defaultHomeserver` | empty | your homeserver, if you want it prefilled |

The App Group must be the same in all of these places (on the Mac: the same in all Mac places). If it differs, the app still runs, but notifications only
show "New message" without sender and text, because the extension cannot open the app's database.

Leave these as they are: method channel names (`com.deltastone.chat/…`), Matrix event and account data types
(`com.deltastone.…`, `de.deltastone.…`) and the Android IDs. They are internal names, not tied to any Apple
account, and the bridges in `server/` expect some of them.

## 3. Rust for the iPhone build

The notification service extension decrypts messages with a small Rust library (`ios/NotificationCrypto`), which
Xcode builds in the "Build NotificationCrypto" phase. Install once:

```bash
brew install rustup && rustup default stable && rustup target add aarch64-apple-ios aarch64-apple-ios-sim
```

The macOS build does not need Rust.

## 4. Push gateway (Sygnal)

The app registers its device token with Synapse as a pusher. Synapse sends only the room and event ID (no message
content) to your Sygnal, and Sygnal forwards that to Apple.

1. Copy the APNs `.pem` files from step 1 to the Sygnal data folder.
2. `cp server/sygnal.example.yaml sygnal.yaml` and set the two app entries to your app ID:
   - `com.example.messenger.*` → production certificate (TestFlight, App Store, ad hoc)
   - `com.example.messenger-sandbox.*` → sandbox certificate (installed from Xcode with a development profile)

   The app registers its pusher as `<app ID>.<device ID>`, or `<app ID>-sandbox.<device ID>` for sandbox builds;
   that is how Sygnal picks the certificate.
3. Start Sygnal next to Synapse and make sure Synapse may reach it: its address must be inside
   `ip_range_whitelist` in `homeserver.yaml`.
4. Put the URL at which Synapse reaches Sygnal (`http://<sygnal>:5000/_matrix/push/v1/notify`) into
   `pushNotificationsGatewayUrl` (step 2).
5. In `homeserver.yaml` set `refreshable_access_token_lifetime` to something long such as `7d`. The extension uses
   the app's stored access token; with Synapse's short default it has often expired, and notifications arrive
   without text.

`ios/Runner/Runner.entitlements` has `aps-environment` set to `development`. For an App Store or TestFlight
build, Xcode switches it to production when you archive.

**Android** does not use Sygnal. It gets push through [UnifiedPush](https://unifiedpush.org): install the ntfy app on the
phone and, if you want your own server, run ntfy next to Synapse. Nothing has to be changed in the app. The steps are in
[`server/README.md`](../server/README.md#android-ntfy) (German), the server config in
[`server/ntfy.example.yml`](../server/ntfy.example.yml).

## 5. Build

```bash
fvm flutter pub get
fvm flutter run --release
```

Or open `ios/Runner.xcworkspace` / `macos/Runner.xcworkspace` in Xcode and run from there. Check the Rust library
alone with `cd ios/NotificationCrypto && cargo test`.
