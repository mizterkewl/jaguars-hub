# Jaguars Hub

Native Mac app (SwiftUI) for Jaguars Academy Elite Inc. One app for the coach and the players.

- **Coach:** Home, Schedule, Reminders, Roster, Games & Box Scores, Season Stats, Gallery, News, Store & Orders, Registrations, Playbook, Inbox, Player Accounts.
- **Players:** Playbook and Inbox, after the coach approves their account.

Data lives in the team's Supabase project (`hub_docs`, `hub_playbook`, and the `hub_*` inbox tables), with a copy cached on each Mac in `~/Library/Application Support/Jaguars Hub` so the app works offline.

## Build

Requires Xcode 16 or newer. Runs on macOS 13 Ventura or newer.

1. Open `JaguarsHub.xcodeproj`.
2. Choose **Product > Run**, or build from Terminal:

```bash
xcodebuild -project JaguarsHub.xcodeproj -scheme JaguarsHub -configuration Release -derivedDataPath build build
```

The app ends up at `build/Build/Products/Release/Jaguars Hub.app`.

## Project layout

| Folder | What's in it |
| --- | --- |
| `JaguarsHub/App` | App entry, menus, sidebar, sign-in |
| `JaguarsHub/Core` | Supabase client, team data store, inbox, photo/video cache |
| `JaguarsHub/Views` | One file per area: schedule, team, media, playbook, inbox |
| `JaguarsHub/Resources` | App icon and logo |

Files added to `JaguarsHub/` are picked up by Xcode automatically.

## Keyboard shortcuts

⌘1–⌘7 switch sections, ⌘N adds an item in the current section, ⌘R syncs.

© 2026 Jaguars Academy Elite Inc.
