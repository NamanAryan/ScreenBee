<p align="center">
  <img src="ScreenBee/Assets.xcassets/AppIcon.appiconset/icon-1024.png" width="120" alt="ScreenBee icon: a bee holding a widget">
</p>

<h1 align="center">ScreenBee</h1>

<p align="center">
  Hand-drawn widgets for your <b>iPhone</b> and <b>Mac</b>.<br>
  Make a widget in the app, then put it on your Home Screen, Lock Screen or desktop.<br>
  Free, no account, no servers.
</p>

<p align="center">
  <img src="docs/screenshots/gallery.png" width="250" alt="Gallery">
  <img src="docs/screenshots/my-widgets.png" width="250" alt="My Widgets">
  <img src="docs/screenshots/editor-style.png" width="250" alt="Style editor">
</p>

## Widgets

| Countdown | Quote | Calendar |
|:---:|:---:|:---:|
| <img src="docs/screenshots/countdown-layouts.png" width="250"> | <img src="docs/screenshots/quote.png" width="250"> | <img src="docs/screenshots/calendar-widgets.png" width="250"> |
| Days until, or since | Your quotes, or a random one | Your month and events |

| Clock | World clock | Weather |
|:---:|:---:|:---:|
| <img src="docs/screenshots/clock-faces.png" width="250"> | <img src="docs/screenshots/clock-cities.png" width="250"> | <img src="docs/screenshots/weather.png" width="250"> |
| Five faces, from analog to a bee | Up to four more cities | Any town, or where you are |

| Steps | Steps on the Lock Screen |
|:---:|:---:|
| <img src="docs/screenshots/steps-home.png" width="300"> | <img src="docs/screenshots/steps-lock.png" width="300"> |
| Your step goal as a ring, with your week on medium. Tap once for ↻ to update now | Ring, bar or one line under the clock (iPhone only) |

Also **Photos**: your pictures on rotation.

## Make it yours

<img src="docs/screenshots/widgets-honey.png" width="300" alt="Widgets in Honey mode"> <img src="docs/screenshots/widgets-dark.png" width="300" alt="Widgets in Dark mode">

- **Hand-drawn** or **Clean** look, in 14 colour modes
- Any accent colour, a gradient or your own photo as the background
- Hand-lettered or classic fonts
- A built-in calendar: tap the widget to see your day, and add events

## Install

You need a **Mac** with **Xcode** (free on the Mac App Store). No paid Apple developer account.
Works on **iPhone with iOS 18+** and **Mac with macOS 15+**.

### 1. Get the code

Pick one:

<table>
<tr><th>With Git</th><th>Without Git</th></tr>
<tr><td valign="top">

In **Terminal**:

```sh
git clone https://github.com/NamanAryan/ScreenBee.git
cd ScreenBee
open -e Config.xcconfig
```

</td><td valign="top">

1. On this page, click **Code › Download ZIP**.
2. Double-click the ZIP in Downloads to unzip it.
3. In the **ScreenBee** folder, open `Config.xcconfig` with TextEdit.

</td></tr>
</table>

Then in `Config.xcconfig`, change `com.namanaryan` to your own, like `com.yourname`, and save.

### 2. Sign in

1. Double-click `ScreenBee.xcodeproj` in the ScreenBee folder to open it in Xcode.
2. In Xcode, go to **Settings › Accounts**, press **+** and add your Apple ID.
3. Click **ScreenBee** at the top of the left sidebar. Under **Signing & Capabilities**, set **Team** to your name for these targets:
   - iPhone: `ScreenBee` and `ScreenBeeWidgets`
   - Mac: `ScreenBeeMac` and `ScreenBeeMacWidgets`

### 3. Run it

**On iPhone**

1. Plug in your iPhone and tap **Trust**.
2. In Xcode's top bar, choose **ScreenBee** and your iPhone, then press **▶︎**.
3. First time only: on the iPhone, turn on **Developer Mode** if asked (Settings › Privacy & Security), then trust your Apple ID in **Settings › General › VPN & Device Management**.
4. Long-press the Home Screen › **Edit › Add Widget** › **ScreenBee**.

The free signing lasts 7 days. After that, plug in and press **▶︎** again. Your widgets are kept.

**On Mac**

1. In Xcode's top bar, choose **ScreenBeeMac** and **My Mac**, then press **▶︎**.
2. To keep it: **Product › Show Build Folder in Finder**, open **Products › Debug**, and drag **ScreenBee** into **Applications**.
3. Right-click the desktop › **Edit Widgets** › **ScreenBee**.

### Update

- **With Git:** in the ScreenBee folder run `git pull --autostash`, then press **▶︎** again.
- **Without Git:** download the ZIP again, redo steps 1 and 2 in the new folder, then press **▶︎**.

Your setups stay either way.

## Privacy

Everything stays on your device. Only two things go online: **random quotes** (nothing about you is sent) and **weather** (the place you pick, or roughly where you are).

## Credits

Weather by [Open-Meteo.com](https://open-meteo.com) (CC BY 4.0) · Quotes from [ZenQuotes.io](https://zenquotes.io) · Fonts under the SIL Open Font License: Shantell Sans, Gaegu, Caveat, Patrick Hand, Instrument Serif, Nunito, JetBrains Mono · Sample photo by Vultilion

<details>
<summary><b>For developers</b></summary>

- The Xcode project comes from `project.yml` via [XcodeGen](https://github.com/yonaskolb/XcodeGen): run `xcodegen generate` after changing it.
- `BUNDLE_PREFIX` in `Config.xcconfig` sets every bundle ID and the App Group. On the Mac the App Group is `TEAMID.<BUNDLE_PREFIX>.screenbee`.
- Tests: `xcodebuild test -project ScreenBee.xcodeproj -scheme ScreenBee -destination 'platform=iOS Simulator,name=iPhone 17e'`

```
ScreenBee/          App: Gallery, My Widgets, Settings, editor, calendar
ScreenBeeWidgets/   Widget extension, one widget per type
Mac/                Mac app and widget settings
Shared/Core/        Setups, styles, hand-drawn shapes, storage
Shared/Plugins/     One folder per widget type
ScreenBeeTests/     Tests
```

**Add a widget type:** make a `WidgetPlugin` in `Shared/Plugins/<Name>/`, list it in `Plugins.all` (`Shared/Core/Plugin.swift`), then add its file in `ScreenBeeWidgets/Plugins/` and the widget bundle.

</details>
