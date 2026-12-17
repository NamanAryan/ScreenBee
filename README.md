<p align="center">
  <img src="ScreenBee/Assets.xcassets/AppIcon.appiconset/icon-1024.png" width="128" alt="ScreenBee icon: a bee holding a widget">
</p>

<h1 align="center">ScreenBee</h1>

<p align="center"><b>A little hand-drawn shop of Home Screen widgets.</b><br>
Make a widget in the app, then pick it from <i>Edit Widget</i> on your Home Screen.</p>

<p align="center">
  <img src="docs/screenshots/gallery.png" width="250" alt="Gallery">
  <img src="docs/screenshots/my-widgets.png" width="250" alt="My Widgets">
  <img src="docs/screenshots/editor-style.png" width="250" alt="Style editor">
</p>

## Widgets

| Countdown | Quote | Calendar |
|:---:|:---:|:---:|
| <img src="docs/screenshots/countdown-layouts.png" width="250"> | <img src="docs/screenshots/quote.png" width="250"> | <img src="docs/screenshots/calendar-widgets.png" width="250"> |
| Number, ring, tear-off page or journey. Days, weeks or months. | Your own lines, or a random one with its author. Shuffle. | Your month with events, crowded days, and a "+N more" row. |

**Photos** turns an album into a widget that changes on its own or when you tap it.

## Every widget, your way

| Honey | Dark |
|:---:|:---:|
| <img src="docs/screenshots/widgets-honey.png" width="300"> | <img src="docs/screenshots/widgets-dark.png" width="300"> |

- **Hand-drawn or Clean**: each look has its own fonts. Marker, Pencil, Scribble and Print for Hand-drawn; SF Pro, Rounded, Serif and Mono for Clean.
- **14 modes**: Auto, Light, Dark, Honey, Sage, Mist, Peach, Lilac, Sky, Mint, Candy, Cherry, Night and Cocoa.
- **Any accent colour**, plus a solid, gradient or photo background.

## Calendar

| Month and agenda | Crowded day | Grid style |
|:---:|:---:|:---:|
| <img src="docs/screenshots/calendar-month.png" width="250"> | <img src="docs/screenshots/calendar-app.png" width="250"> | <img src="docs/screenshots/calendar-grid.png" width="250"> |

- Tap the widget to open the calendar. Tap a date, an event or **+N more** to go straight there.
- Add, edit and delete events, including repeats and alerts.
- Save events **only in ScreenBee** (no permission needed), or to **iPhone calendars**, which sync through your own accounts.
- Pick a full grid, week dividers or no lines, and set line opacity and weight, spacing, and chips, bars or dots for events.

## Settings

<img src="docs/screenshots/settings.png" width="250" align="right" alt="Settings">

- Light, Dark or System appearance for the app.
- Connect iPhone calendars and choose where new events go.
- Export and import one backup file with every setup and photo.
- Your widgets and photos stay on your iPhone. There's no account.

<br clear="right">

## Build it

Requires Xcode 16 or later and an iPhone on iOS 18 or later.

```sh
brew install xcodegen
xcodegen generate
open ScreenBee.xcodeproj
```

Set your own team in `project.yml` (`DEVELOPMENT_TEAM`) and App Group (`group.com.namanaryan.screenbee`), then run on your iPhone. Tests: `xcodebuild test -scheme ScreenBee -destination 'platform=iOS Simulator,name=iPhone 17e'`.

<sub>Fonts: Shantell Sans, Gaegu, Caveat, Patrick Hand, Instrument Serif, Nunito and JetBrains Mono, all under the SIL Open Font License. Random quotes from ZenQuotes.io. Sample photo by Vultilion, CC BY 2.0.</sub>
