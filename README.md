<p align="center">
  <img src="ScreenBee/Assets.xcassets/AppIcon.appiconset/icon-1024.png" width="128" alt="ScreenBee icon: a bee holding a widget">
</p>

<h1 align="center">ScreenBee</h1>

<p align="center">A playful, hand-drawn <b>Home Screen widget store</b> for iPhone and Mac.<br>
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

| Clock | World clock | Weather |
|:---:|:---:|:---:|
| <img src="docs/screenshots/clock-faces.png" width="250"> | <img src="docs/screenshots/clock-cities.png" width="250"> | <img src="docs/screenshots/weather.png" width="250"> |
| Analog, Digital, Words, Bee and Flower faces. Add a greeting, the date, temperature, your next event or how much of the day is gone. | Up to four more cities, with day or night and the time difference. | Any town or **Where I am**, in °C or °F. Next hours and days, and a bee with an umbrella when it's wet. |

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

## Install on your iPhone

You need a **Mac** and an **iPhone** with iOS 18 or later. It's free; you don't need a paid Apple developer account.

1. **Get Xcode** from the Mac App Store (free) and open it once.
2. **Download ScreenBee**: on this page tap **Code › Download ZIP**, then unzip it.
3. **Make it yours**: open `Config.xcconfig` in TextEdit and change `com.namanaryan` to something unique, such as `com.yourname`. Save.
4. **Open** `ScreenBee.xcodeproj` (double-click it).
5. **Sign in**: in Xcode choose **Xcode › Settings › Accounts › +** and add your Apple ID.
6. **Pick your team**: click **ScreenBee** at the top of the left sidebar. Then, for both **ScreenBee** and **ScreenBeeWidgets** under *Targets*, open **Signing & Capabilities** and set **Team** to your name (Personal Team).
7. **Plug in your iPhone**, unlock it and tap **Trust**. Choose your iPhone at the top of the Xcode window, then press **▶︎ Run**.
8. **First time only**, on the iPhone:
   - If asked, turn on **Settings › Privacy & Security › Developer Mode** and restart.
   - Go to **Settings › General › VPN & Device Management**, tap your Apple ID and choose **Trust**.
9. **Add a widget**: long-press the Home Screen, tap **Edit › Add Widget**, then search for **ScreenBee**.

> With a free Apple ID the app stops opening after **7 days**. Plug in and press ▶︎ Run again to renew it. Your widgets and events are kept.

## Install on your Mac

You need a Mac with **macOS 15** or later and Xcode. It's free too. The Mac app has every widget except Steps, because the Mac has no Health app. Its setups are separate from your iPhone's; use **Settings › Backup** to copy them across.

1. Do steps **1 to 5** above (Xcode, download, `Config.xcconfig`, open the project, sign in).
2. **Pick your team** for **ScreenBeeMac** and **ScreenBeeMacWidgets** under *Targets* (Signing & Capabilities › Team).
3. **Choose the Mac app**: at the top of the Xcode window, set the scheme to **ScreenBeeMac** and the destination to **My Mac**, then press **▶︎ Run**.
4. **Keep it**: in Xcode choose **Product › Show Build Folder in Finder**, open **Products › Debug**, and drag **ScreenBee** into your **Applications** folder. Open it from there from now on.
5. **Add a widget**: right-click the desktop, choose **Edit Widgets**, and search for **ScreenBee**. Pick a setup with right-click › **Edit "…"** on the widget.

<details>
<summary>Developer notes</summary>

- The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen). After changing `project.yml`, run `xcodegen generate`.
- `BUNDLE_PREFIX` in `Config.xcconfig` sets the bundle IDs and the App Group in one place. You can also put your team ID in `DEVELOPMENT_TEAM` there instead of picking it in Xcode.
- On the Mac the App Group is `TEAMID.<BUNDLE_PREFIX>.screenbee` (team-prefixed, so it needs no paid account).
- Tests: `xcodebuild test -project ScreenBee.xcodeproj -scheme ScreenBee -destination 'platform=iOS Simulator,name=iPhone 17e'`

</details>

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

Your widgets, photos and ScreenBee-only events are stored in the app's shared App Group folder on your device. iPhone calendars are read and written on the device; their own accounts (iCloud, Google…) handle syncing. **Get a random quote** fetches a quote from the internet and sends nothing about you. **Weather** sends the place you pick to the weather service, or roughly where you are (to about 1 km) if you choose **Where I am**.

## Credits

- Weather by [Open-Meteo.com](https://open-meteo.com), CC BY 4.0
- Random quotes from [ZenQuotes.io](https://zenquotes.io)
- Fonts under the SIL Open Font License: Shantell Sans, Gaegu, Caveat, Patrick Hand, Instrument Serif, Nunito, JetBrains Mono (licence files in `Shared/Resources/Fonts`)
- Sample flower photo by Vultilion
