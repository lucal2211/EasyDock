<p align="center"><img src="EasyDock/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="128" alt="EasyDock icon"></p>

# EasyDock

A Dock for macOS with widgets, workspaces and Liquid Glass. It starts with the same apps and folders as your macOS Dock and can take its place. Free and open source, and the sibling of [EasyNotch](https://github.com/lucal2211/EasyNotch) and [MenuHide](https://github.com/lucal2211/MenuHide).

## Features

| | |
|---|---|
| **Dock** | Apps, folders, files, web links, separators, spaces and the trash. Magnification, running and active markers, badges, launch bounce, drag to reorder, drop files on apps, folders that open as a grid, **app folders** you create and name yourself (drag apps onto them), your own picture for any icon. |
| **Windows** | Previews when you rest on a running app; the window list, hide and quit on right-click. |
| **Widgets** | 66 of them, see below. Click one to open its panel. |
| **Workspaces** | Every workspace has its own apps, folders, links, widgets and theme. Switch with ⌃⌥1 … ⌃⌥9, ⌃⌥W for the next one, or by swiping sideways over the Dock. Ready-made: Work, Music, Design, Code. |
| **Themes** | Eight still ones (Liquid Glass, Clear Glass, Frosted, Dark, Light, Cards, Slab, Accent Color) and six animated ones (Neon City, Meadow, Night Rain, Winter, Aurora, Deep Space), plus four icon styles. |
| **AI agents** | Follows Claude Code and Codex and tells you when they are done or need you. |
| **Position** | Bottom, left or right, on any display. Hides always, never, or only when a window covers it. |
| **English & German** | Follows the system language, switchable in Settings. |

### Widgets

- **Media:** Now Playing, Mini Player, Lyrics (synced), Equalizer, Volume Mixer, Sound Output, Volume, Microphone
- **Time & weather:** Clock, Analog Clock, World Clock, Date, Calendar & Meetings, Reminders, Countdown, Day Progress, Year Progress, Week Number, Weather, Forecast, Sunrise & Sunset, Moon Phase
- **Productivity:** Timer, Stopwatch, Focus Timer, To-Dos, Quick Note, Clipboard, File Shelf, Calculator, Color Picker, Screenshot, Mail, Downloads, Water, Counter
- **System:** System Overview, CPU, Memory, Disk, Network, Battery, Device Batteries, Uptime, IP Address, Brightness, Keep Awake, Dark Mode, Night Shift, Wi-Fi, Desktop Icons, Hidden Files, Display Off, Screen Saver, Lock Screen, Eject Disks
- **Developer:** AI Agents, Claude Code Usage, GitHub Contributions, Command Output, Run Shortcut, Website Status
- **Extras:** Dice, Coin Flip, Breathe, Photo

## Installation

Requires macOS 26 or later.

1. Download `EasyDock-x.y.dmg` from [Releases](../../releases), open it and drag `EasyDock.app` to **Applications**.
   Or with [Homebrew](https://brew.sh): `brew tap lucal2211/easydock https://github.com/lucal2211/EasyDock && brew install --cask easydock`
2. The app is not notarized. If macOS blocks the first launch, click **Open Anyway** in *System Settings → Privacy & Security*.
3. Turn on **Replace the macOS Dock** in the settings when you like what you see. Until then both are visible.

Right-click the Dock to add tiles and to open the settings.

### Permissions

All optional; everything else works without them.

| Permission | Used for |
|---|---|
| Accessibility | Windows that end at the Dock, badges and the window list of an app |
| Screen Recording | Window previews |
| Calendar, Reminders | Their widgets |
| System audio | Volume Mixer |

## How it works

| Part | Notes |
|---|---|
| Replacing the Dock | macOS can't run without its Dock (it also runs Mission Control). EasyDock sets it to hide with a very long delay and restores your own values when it quits. If EasyDock ever crashes, open it again or run `/Applications/EasyDock.app/Contents/MacOS/EasyDock --restore-dock`. |
| Windows and the Dock | Only Apple's Dock can reserve screen space. With Accessibility access EasyDock shortens maximized and tiled windows so they end at the Dock; without it, *Hide automatically → When a window covers it* keeps them usable. |
| Badges | Read from the macOS Dock through Accessibility, also while it is hidden. |
| Minimized windows | Listed on right-click; the animation still goes to the hidden macOS Dock. |
| Data | Weather from Open-Meteo, lyrics from LRCLIB, contributions from the public GitHub profile page. No account, no tracking. Tiles are stored in `~/Library/Application Support/EasyDock/workspaces.json`. |

### Command line

```sh
EasyDock=/Applications/EasyDock.app/Contents/MacOS/EasyDock
$EasyDock --workspace Music      # or a number
$EasyDock --next-workspace
$EasyDock --open calculator      # opens the panel of a widget in the current workspace
$EasyDock --theme aurora
$EasyDock --settings widgets
```

## Building

Open `EasyDock.xcodeproj` in Xcode 26 or later and run. After adding or removing source files, run `Scripts/generate-project.sh`. `Tests/run.sh` runs the logic tests; CI runs them on every push.

## License

MIT, see [LICENSE](LICENSE). Contains [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (BSD 3-Clause, see `Vendor/mediaremote-adapter`).
