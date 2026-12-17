# 🐝 ScreenBee

A playful, hand-drawn **Home Screen widget store** for iPhone. Make a widget setup in the app, then pick it from the widget's **Edit Widget** screen. Everything you make stays on your phone: no account, no servers.

## Widgets

| Widget | What it shows |
|---|---|
| **Countdown** | Days until (or since) a date. Number, Ring, Page and Journey layouts. Count in days, weeks or months, repeat yearly, custom label, progress from a start date. |
| **Quote** | A rotating list of quotes or notes with a tap-to-advance button. Add your own, or tap **Get a random quote** (14 built-in quotes if offline). Shuffle or keep in order. |
| **Photos** | Your chosen photos on rotation, with tap-to-reveal next and manual, timed or random shuffle. |
| **Calendar** | Your month at a glance with today marked and events from your iPhone calendars. |

## Make it yours

- **Two looks:** *Hand-drawn* (wobbly ink frame, squiggles, hand-lettered fonts) or *Clean*.
- **14 modes:** Auto, Light, Dark, Honey, Sage, Mist, Peach, Lilac, Sky, Mint, Candy, Cherry, Night, Cocoa.
- **Accent colour:** six swatches or any colour.
- **Background:** solid, gradient or your own photo.
- **Fonts:**
  - Hand-drawn: Marker, Pencil, Scribble, Print
  - Clean: SF Pro, Rounded, Serif, Mono
- **Padding** and layout options per widget.
- Tap a widget to jump straight to its settings in the app.
- **Backup:** export and import all your setups.
- App appearance: System, Light or Dark.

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

## Project layout

```
ScreenBee/          App: Gallery, My Widgets, Settings, setup editor
ScreenBeeWidgets/   Widget extension: one widget per type, shared timeline provider
Shared/Core/        Setup model, styles and palettes, hand-drawn shapes, storage
Shared/Plugins/     One folder per widget type
Shared/Resources/   Fonts, bee artwork, sample photo
Design/             Logo source files
project.yml         XcodeGen project definition
```

### Adding a widget type

1. Create a type conforming to `WidgetPlugin` in `Shared/Plugins/<Name>/`.
2. Register it in `Plugins.all` (`Shared/Core/Plugin.swift`).
3. Add its widget file in `ScreenBeeWidgets/Plugins/` and list it in the widget bundle.

## Privacy

Your widgets and photos are stored in the app's shared App Group folder on your device. Calendar events are read on the device only. **Get a random quote** fetches a quote from the internet and sends nothing about you.

## Credits

- Random quotes from [ZenQuotes.io](https://zenquotes.io)
- Fonts under the SIL Open Font License: Shantell Sans, Gaegu, Caveat, Patrick Hand, Instrument Serif, Nunito, JetBrains Mono (licence files in `Shared/Resources/Fonts`)
- Sample flower photo by Vultilion
