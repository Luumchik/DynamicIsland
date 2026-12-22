<div align="center">

<img src="docs/icon.png" width="128" alt="Dynamic Island icon">

# Dynamic Island for macOS

**A Dynamic Island for your Mac. It sits around the notch (or at the top edge on Macs without one) and shows music, a timer, system stats, calendar and AirPods, all in a smooth spring-animated pill.**

![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-lightgrey?logo=apple)
![Swift](https://img.shields.io/badge/Swift-AppKit%20%2B%20WebKit-orange?logo=swift)
![WidgetKit](https://img.shields.io/badge/WidgetKit-6%20widgets-blue)
![Languages](https://img.shields.io/badge/languages-EN%20%7C%20RU-brightgreen)

English · [Русский](README.ru.md)

</div>

---

<p align="center">
  <img src="docs/settings.png" width="800" alt="Dynamic Island settings with a live preview of the idle, compact and expanded states">
</p>

## Features

- **The island.** A transparent panel over the notch that never steals focus and lets clicks through everywhere except on the island itself. It expands on hover or on click (your choice) with spring animation, and peeks automatically when the track changes or a timer ends. It follows the notch size on its own, or you can set the size by hand.
- **Music.** Shows the current track, artwork and a waveform, with playback controls. Works with **Spotify** and **Apple Music**, and with web players in your browser: **YouTube Music, YouTube, Spotify Web, SoundCloud and Yandex Music** in Safari, Chrome, Brave and Edge.
- **Timer.** A countdown with a label and an optional sound.
- **Clock.** 12 or 24 hour time, optional seconds and date, and world clocks.
- **System.** Live CPU load and battery level with charging state.
- **AirPods.** An animation when AirPods, Beats or other Bluetooth headphones connect, with the battery level of the earbuds and the case.
- **Apple Apps panel.** Open with the ▦ button in the expanded island, from the menu bar, or with **Control + Option + Space**. It lists the Apple apps installed on your Mac, supports search in English and Russian, favorites and recents. Notes, Reminders, Calendar, Shortcuts, Calculator, Clock, Finder, Preview, System Settings, Music, Photos, Safari, Maps, Weather, Mail, Messages, FaceTime and TextEdit are covered, depending on your macOS version.
- **Notes, Calendar and Reminders.** Upcoming events and reminders and your latest notes, right in the island.
- **Desktop widgets (WidgetKit).** Six widgets with data from the island: Now Playing, Timer, System, Clock, Notes and Calendar.
- **Customization.** Background (black, graphite, tinted or a custom color), accent color, corner radius, expanded size, spring response and damping, widget order and visibility, auto-rotation between widgets, display choice, launch at login and Dock icon.
- **English and Russian** interface, following the system language by default.

## Requirements

- macOS 14 (Sonoma) or newer
- Xcode 15 or newer to build from source

## Build and run

```bash
git clone https://github.com/Luumchik/DynamicIsland.git
cd DynamicIsland
open DynamicIsland.xcodeproj
```

Select the **DynamicIsland** scheme and press **⌘R**.

For a local run choose **Sign to Run Locally** in *Signing & Capabilities*. If Xcode asks for a Team, select your own for both the app and the widget extension. The bundle IDs are the placeholders `com.local.dynamicisland` and `com.local.dynamicisland.widgets`.

## Permissions

macOS asks for access the first time a feature needs it:

| Feature | Permission |
| --- | --- |
| Music, Spotify, Notes | *Privacy & Security → Automation* |
| Browser players | Automation, plus *Allow JavaScript from Apple Events*: in Safari under *Develop*, in Chrome, Brave and Edge under *View → Developer* |
| Calendar | Calendar access |
| Reminders | Reminders access |

If you denied a request by accident, you can re-enable it in System Settings → Privacy & Security.

## How it works

The island and the settings window are web views (HTML, CSS and JavaScript with a spring physics engine) hosted in a native AppKit shell. A small bridge connects the two: JavaScript sends messages to Swift, and Swift pushes state back.

- Music is read through AppleScript for Spotify and Music, and through Media Session scripts injected into browser tabs for web players.
- Calendar and Reminders use EventKit. Notes use AppleScript.
- AirPods are detected through `system_profiler`, so no extra frameworks or rights are needed.
- Widgets get their data from `~/Library/Application Support/DynamicIsland/shared.json`, which the app updates and WidgetKit reloads, not more often than about every 8 seconds.
- Taps in widgets come back to the app through the `dynamicisland://` URL scheme.

## Project structure

```
DynamicIsland/
├── DynamicIsland/                  The app
│   ├── main.swift, AppDelegate.swift
│   ├── AppController.swift         JS ↔ Swift bridge, windows, menu, URL scheme
│   ├── IslandController.swift      The panel over the notch, geometry, mouse tracking
│   ├── MusicService.swift          Spotify, Music and browser players
│   ├── SystemService.swift         CPU, battery, AirPods, Notes, Calendar, Reminders
│   ├── QuickDesk.swift             Apple Apps panel and the global hotkey
│   ├── SettingsStore.swift         Settings with validation
│   ├── SettingsWindowController.swift
│   ├── WidgetSync.swift            Writes shared.json and refreshes widgets
│   ├── Web/                        Island and settings UI (HTML, CSS, JS)
│   └── Resources/                  App and menu bar icons
├── DynamicIslandWidgets/           WidgetKit extension
├── Shared/SharedState.swift        Data model shared by the app and the widgets
└── DynamicIsland.xcodeproj
```

## Author

Made by [@Luumchik](https://github.com/Luumchik).
