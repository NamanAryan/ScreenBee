<p align="center">
  <img src="ScreenBee/Assets.xcassets/AppIcon.appiconset/icon-1024.png" width="128" alt="ScreenBee icon: a bee holding a widget">
</p>

<h1 align="center">🐝 ScreenBee</h1>

<p align="center">A playful, hand-drawn <b>Home Screen widget store</b> for iPhone.<br>
Make a widget setup in the app, then pick it from the widget's <b>Edit Widget</b> screen. No account, no servers.</p>

<p align="center">
  <img src="docs/screenshots/gallery.png" width="250" alt="Gallery">
  <img src="docs/screenshots/my-widgets.png" width="250" alt="My Widgets">
  <img src="docs/screenshots/editor-style.png" width="250" alt="Style editor">
</p>

## Widgets

| Countdown | Quote | Calendar |
|:---:|:---:|:---:|
| <img src="docs/screenshots/countdown-layouts.png" width="250"> | <img src="docs/screenshots/quote.png" width="250"> | <img src="docs/screenshots/calendar-widgets.png" width="250"> |
| Number, Ring, Page and Journey layouts. Days, weeks or months, repeat yearly, custom label. | Your own quotes, or **Get a random quote** (14 built-in ones if offline). Shuffle or in order. | Your month with events, multi-day spans and a **+N more** row on busy days. |

**Photos** shows your chosen photos on rotation, with tap-to-reveal next and manual, timed or random shuffle.

## Make it yours

| Honey | Dark |
|:---:|:---:|
| <img src="docs/screenshots/widgets-honey.png" width="300"> | <img src="docs/screenshots/widgets-dark.png" width="300"> |

- **Two looks:** *Hand-drawn* (wobbly ink frame, squiggles, hand-lettered fonts) or *Clean*.
- **14 modes:** Auto, Light, Dark, Honey, Sage, Mist, Peach, Lilac, Sky, Mint, Candy, Cherry, Night, Cocoa.
- **Accent colour:** six swatches or any colour. **Background:** solid, gradient or your own photo.
- **Fonts:** Marker, Pencil, Scribble, Print for Hand-drawn; SF Pro, Rounded, Serif, Mono for Clean.
- **Padding** and layout options per widget. **Backup:** export and import all your setups.

## Calendar

| Month and agenda | Crowded day | Grid style |
|:---:|:---:|:---:|
| <img src="docs/screenshots/calendar-month.png" width="250"> | <img src="docs/screenshots/calendar-app.png" width="250"> | <img src="docs/screenshots/calendar-grid.png" width="250"> |

- Tap the widget to open the calendar. On medium and large widgets, tap a date, an event or **+N more** to jump straight there.
- Add, edit and delete events with repeats, alerts, location and notes.
- Save events **Only in ScreenBee** (no calendar permission needed), or to **iPhone calendars**, which sync through your own accounts.
- Each widget picks which calendars it shows, including subscribed ones such as a football fixture list.
- Full grid, week dividers or none, with line opacity, weight, cell spacing, and chips, bars or dots for events.

## Settings

<img src="docs/screenshots/settings.png" width="250" align="right" alt="Settings">

- App appearance: System, Light or Dark.
- Connect iPhone calendars and choose where new events go.
- Export and import a backup of every setup and photo.

<br clear="right">

## Requirements

- iOS 18 or later
- Xcode 16 or later
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

## Build

```bash
git clone https://github.com/NamanAryan/ScreenBee.git
cd ScreenBee
xcodegen generate
open ScreenBee.xcodeproj
```

1. In **Signing & Capabilities**, choose your team for both the `ScreenBee` and `ScreenBeeWidgets` targets.
2. If you use your own bundle ID, also change the App Group (`group.<your-prefix>.screenbee`) in both entitlements files and in `Shared/Core/AppGroup.swift`.
3. Run on your iPhone, then long-press the Home Screen › **+** › **ScreenBee**.

> With a free Apple ID, apps installed from Xcode stop opening after 7 days. Run it from Xcode again to renew.

Tests: `xcodebuild test -project ScreenBee.xcodeproj -scheme ScreenBee -destination 'platform=iOS Simulator,name=iPhone 17e'`

## Project layout

```
ScreenBee/          App: Gallery, My Widgets, Settings, setup editor
ScreenBee/Calendar/ In-app calendar, agenda, event editor
ScreenBeeWidgets/   Widget extension: one widget per type, shared timeline provider
ScreenBeeTests/     Calendar layout, date and storage tests
Shared/Core/        Setup model, styles and palettes, hand-drawn shapes, storage
Shared/Plugins/     One folder per widget type
Shared/Resources/   Fonts, bee artwork, sample photo
Design/             Logo source files
docs/screenshots/   Images for this README
project.yml         XcodeGen project definition
```

### Adding a widget type

1. Create a type conforming to `WidgetPlugin` in `Shared/Plugins/<Name>/`.
2. Register it in `Plugins.all` (`Shared/Core/Plugin.swift`).
3. Add its widget file in `ScreenBeeWidgets/Plugins/` and list it in the widget bundle.

## Privacy

Your widgets, photos and ScreenBee-only events are stored in the app's shared App Group folder on your device. iPhone calendars are read and written on the device; their own accounts (iCloud, Google…) handle syncing. **Get a random quote** fetches a quote from the internet and sends nothing about you.

## Credits

- Random quotes from [ZenQuotes.io](https://zenquotes.io)
- Fonts under the SIL Open Font License: Shantell Sans, Gaegu, Caveat, Patrick Hand, Instrument Serif, Nunito, JetBrains Mono (licence files in `Shared/Resources/Fonts`)
- Sample flower photo by Vultilion
