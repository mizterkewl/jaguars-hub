# Jaguars Team Hub

Native app (SwiftUI) for Mac, iPhone and iPad, for Jaguars Academy Elite Inc. One app for the coach, players and families.

- **Coach:** Home, Join & Tryouts, Schedule, Reminders, Roster, Games & Box Scores, Season Stats, High School Stats, Gallery, News, Store & Orders.
- **Everyone else:** Home, Join & Tryouts, Schedule, Reminders, Roster, Games & Box Scores, Season Stats, High School Stats, Gallery and News, without signing in.

The side menu and the bottom of Home each have a button to the program's website, jaguarshq.com. It opens in the browser, because the site takes donations and Apple wants those kept out of apps. Both are in `JaguarsHub/Views/WebsitePromo.swift`.

Join & Tryouts links to the official registration form on Cognito Forms, which opens in the browser, so the app never handles those details. Tryout dates are Schedule events with the type "Tryout".

The app has a light and a dark look. The switch at the bottom of the side menu offers Light, Dark and Auto (also under **Appearance** in Settings and in the Mac's View menu); Auto follows the device and is the starting choice. Each device remembers its own. Colours for both looks are in `JaguarsHub/App/Theme.swift`.

Orders and birth dates are for the coach only. `supabase/public-read.sql` is what enforces that; hiding a page in the app isn't enough. A new kind of record stays private until its name is added to the list in that file.

Data lives in the team's Supabase project (`hub_docs`; the other `hub_*` tables are from the messaging, playbook and player accounts removed in 3.16.9), with a copy cached on each Mac in `~/Library/Application Support/Jaguars Hub` so the app works offline.

## Download

**[Download the latest Jaguars Team Hub for Mac](https://github.com/mizterkewl/jaguars-hub/releases/latest)**. Get the `.zip` under **Assets**. It runs on Apple Silicon and Intel Macs with macOS 13 Ventura or newer.

1. Open the downloaded zip to unpack **Jaguars Team Hub.app**, then drag it into **Applications**.
2. The first time only, **right-click** the app, choose **Open**, then click **Open** again. The app isn't notarized by Apple, so a plain double-click is blocked the first time.
   - If macOS still refuses, open **System Settings > Privacy & Security** and click **Open Anyway** next to Jaguars Team Hub.
3. Open the app. Only the coach signs in.

### iPhone and iPad

**[Download the latest Jaguars Team Hub for iPhone/iPad](https://github.com/mizterkewl/jaguars-hub/releases/latest)**. Get the `.ipa` under **Assets**. It needs iOS or iPadOS 18 or newer.

The app isn't on the App Store, so install it with a sideloading tool that signs it with your own Apple ID:

1. Install [Sideloadly](https://sideloadly.io) (Mac or Windows) or [AltStore](https://altstore.io).
2. Connect your iPhone or iPad, drop the `.ipa` into the tool and sign in with your Apple ID.
3. On the device, open **Settings > General > VPN & Device Management**, tap your Apple ID and choose **Trust**. On iOS 16 or later, also turn on **Settings > Privacy & Security > Developer Mode**.
4. Open Jaguars Team Hub. Only the coach signs in.

With a free Apple ID, sideloaded apps stop opening after 7 days. Reinstall (or let AltStore refresh it) to keep using it. TestFlight or the App Store would need a paid Apple Developer account.

## Build

Requires Xcode 16 or newer. Runs on macOS 13 Ventura or newer.

1. Open `JaguarsHub.xcodeproj`.
2. Choose **Product > Run**, or build from Terminal:

```bash
xcodebuild -project JaguarsHub.xcodeproj -scheme JaguarsHub -configuration Release -derivedDataPath build build
```

The app ends up at `build/Build/Products/Release/Jaguars Team Hub.app`.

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
| `JaguarsHub/Core` | Supabase client, team data store, photo/video cache |
| `JaguarsHub/Views` | One file per area: schedule, team, high school stats, store, media, Home sections |
| `JaguarsHub/Resources` | App icon, logo and bundled fonts (SIL Open Font License) |

Files added to `JaguarsHub/` are picked up by Xcode automatically.

## Keyboard shortcuts

⌘1–⌘5 switch sections, ⌘N adds an item in the current section, ⌘R syncs.

© 2026 Jaguars Academy Elite Inc. All rights reserved. See [LICENSE](LICENSE). Bundled fonts are under the SIL Open Font License.
