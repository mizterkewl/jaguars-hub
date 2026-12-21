# Jaguars Hub

Native app (SwiftUI) for Mac, iPhone and iPad, for Jaguars Academy Elite Inc. One app for the coach and the players.

- **Coach:** Home, Schedule, Reminders, Roster, Games & Box Scores, Season Stats, High School Stats, Gallery, News, Store & Orders, Registrations, Playbook, Inbox, Player Accounts.
- **Players:** the visitor pages plus Playbook and Inbox, after the coach approves their account.
- **Visitors:** Home, Schedule, Reminders, Roster, Games & Box Scores, Season Stats, High School Stats, Gallery and News, without signing in.

Orders, registrations and birth dates are for the coach only. `supabase/public-read.sql` is what enforces that; hiding a page in the app isn't enough. A new kind of record stays private until its name is added to the list in that file.

Data lives in the team's Supabase project (`hub_docs`, `hub_playbook`, and the `hub_*` inbox tables), with a copy cached on each Mac in `~/Library/Application Support/Jaguars Hub` so the app works offline.

## Download

**[Download the latest Jaguars Hub for Mac](https://github.com/mizterkewl/jaguars-hub/releases/latest)**. Get the `.zip` under **Assets**. It runs on Apple Silicon and Intel Macs with macOS 13 Ventura or newer.

1. Open the downloaded zip to unpack **Jaguars Hub.app**, then drag it into **Applications**.
2. The first time only, **right-click** the app, choose **Open**, then click **Open** again. The app isn't notarized by Apple, so a plain double-click is blocked the first time.
   - If macOS still refuses, open **System Settings > Privacy & Security** and click **Open Anyway** next to Jaguars Hub.
3. Sign in with your Jaguars Hub account. Players see Playbook and Inbox once the coach approves them.

### iPhone and iPad

**[Download the latest Jaguars Hub for iPhone/iPad](https://github.com/mizterkewl/jaguars-hub/releases/latest)**. Get the `.ipa` under **Assets**. It needs iOS or iPadOS 18 or newer.

The app isn't on the App Store, so install it with a sideloading tool that signs it with your own Apple ID:

1. Install [Sideloadly](https://sideloadly.io) (Mac or Windows) or [AltStore](https://altstore.io).
2. Connect your iPhone or iPad, drop the `.ipa` into the tool and sign in with your Apple ID.
3. On the device, open **Settings > General > VPN & Device Management**, tap your Apple ID and choose **Trust**. On iOS 16 or later, also turn on **Settings > Privacy & Security > Developer Mode**.
4. Open Jaguars Hub and sign in.

With a free Apple ID, sideloaded apps stop opening after 7 days. Reinstall (or let AltStore refresh it) to keep using it. TestFlight or the App Store would need a paid Apple Developer account.

## Build

Requires Xcode 16 or newer. Runs on macOS 13 Ventura or newer.

1. Open `JaguarsHub.xcodeproj`.
2. Choose **Product > Run**, or build from Terminal:

```bash
xcodebuild -project JaguarsHub.xcodeproj -scheme JaguarsHub -configuration Release -derivedDataPath build build
```

The app ends up at `build/Build/Products/Release/Jaguars Hub.app`.

## Releasing an update

Every update ships the same version to this Mac and to GitHub:

```bash
scripts/release.sh 3.1.0 "What changed in this version"
```

It bumps the version, builds one universal Mac app and an iPhone/iPad `.ipa`, installs the Mac app in /Applications, commits, tags `v3.1.0`, pushes and publishes the GitHub release with both downloads. `scripts/release.sh --install-only` puts the latest GitHub release on this Mac.

## Project layout

| Folder | What's in it |
| --- | --- |
| `JaguarsHub/App` | App entry, menus, sidebar, sign-in |
| `JaguarsHub/Core` | Supabase client, team data store, inbox, photo/video cache |
| `JaguarsHub/Views` | One file per area: schedule, team, high school stats, store, media, playbook, inbox, Home sections |
| `JaguarsHub/Resources` | App icon, logo and bundled fonts (SIL Open Font License) |

Files added to `JaguarsHub/` are picked up by Xcode automatically.

## Keyboard shortcuts

⌘1–⌘7 switch sections, ⌘N adds an item in the current section, ⌘R syncs.

© 2026 Jaguars Academy Elite Inc. All rights reserved. See [LICENSE](LICENSE). Bundled fonts are under the SIL Open Font License.
