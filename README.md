<p align="center">
  <img src="apple/ScreenBee/Assets.xcassets/AppIcon.appiconset/icon-1024.png" width="120" alt="ScreenBee icon: a bee holding a widget">
</p>

<h1 align="center">ScreenBee</h1>

<p align="center">
  Hand-drawn widgets for your <b>iPhone</b>, <b>Mac</b> and <b>Android</b> phone.<br>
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

## On Android

<img src="docs/screenshots/android-home.png" width="400" alt="ScreenBee widgets on an Android Home Screen"> <img src="docs/screenshots/android-app.png" width="400" alt="Gallery and My Widgets on Android"> <img src="docs/screenshots/android-editor.png" width="200" alt="Countdown editor on Android">

The same widgets, looks and setups, on your Android Home Screen. Lock Screen widgets are iPhone only.

## Install

- [iPhone and Mac](#iphone-and-mac)
- [Android](#android)

### Get the code

Both apps are in the same download.

Pick one:

<table>
<tr><th>With Git</th><th>Without Git</th></tr>
<tr><td valign="top">

In **Terminal**:

```sh
git clone https://github.com/NamanAryan/ScreenBee.git
cd ScreenBee
```

</td><td valign="top">

1. On this page, click **Code › Download ZIP**.
2. Double-click the ZIP in Downloads to unzip it.

</td></tr>
</table>

You now have a **ScreenBee** folder with `apple/` (iPhone and Mac) and `android/` inside.

### iPhone and Mac

You need a **Mac** with **Xcode** (free on the Mac App Store). No paid Apple developer account.
Works on **iPhone with iOS 18+** and **Mac with macOS 15+**.

#### 1. Set your name

Open `apple/Config.xcconfig` with TextEdit (with Git: `open -e apple/Config.xcconfig`). Change `com.namanaryan` to your own, like `com.yourname`, and save.

#### 2. Sign in

1. Double-click `apple/ScreenBee.xcodeproj` to open it in Xcode.
2. In Xcode, go to **Settings › Accounts**, press **+** and add your Apple ID.
3. Click **ScreenBee** at the top of the left sidebar. Under **Signing & Capabilities**, set **Team** to your name for these targets:
   - iPhone: `ScreenBee` and `ScreenBeeWidgets`
   - Mac: `ScreenBeeMac` and `ScreenBeeMacWidgets`

#### 3. Run it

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

### Android

You need **Android Studio** (free, on Mac, Windows or Linux) and an **Android phone with Android 8+**.

1. Open **Android Studio › Open**, and pick the `android` folder inside ScreenBee. Wait for it to finish loading.
2. On the phone, turn on **USB debugging**: Settings › About phone, tap **Build number** 7 times, then Settings › System › **Developer options › USB debugging**.
3. Plug in the phone and tap **Allow** on it.
4. In Android Studio's top bar, choose your phone and press **▶︎**.
5. Long-press the Home Screen › **Widgets** › **ScreenBee**, drag one out, then pick which setup it shows.

Or from Terminal, without opening Android Studio:

```sh
cd android
./gradlew assembleDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

To install on a phone that isn't plugged in, copy `app-debug.apk` to it and open it. Allow **Install unknown apps** for your Files app when asked.

- No 7-day limit: once installed, it keeps working.
- **Steps** reads from **Health Connect** (built into Android 14+; on older phones install it from the Play Store).
- Lock Screen widgets are iPhone only.

### Update

- **With Git:** in the ScreenBee folder run `git pull --autostash`, then press **▶︎** again (Xcode or Android Studio).
- **Without Git:** download the ZIP again, redo the steps in the new folder, then press **▶︎**.

Your setups stay either way.

## Privacy

Everything stays on your device. Only two things go online: **random quotes** (nothing about you is sent) and **weather** (the place you pick, or roughly where you are).

## Credits

Weather by [Open-Meteo.com](https://open-meteo.com) (CC BY 4.0) · Quotes from [ZenQuotes.io](https://zenquotes.io) · Fonts under the SIL Open Font License: Shantell Sans, Gaegu, Caveat, Patrick Hand, Instrument Serif, Nunito, JetBrains Mono · Sample photo by Vultilion

<details>
<summary><b>For developers</b></summary>

- The Xcode project comes from `apple/project.yml` via [XcodeGen](https://github.com/yonaskolb/XcodeGen): run `xcodegen generate` in `apple/` after changing it.
- `BUNDLE_PREFIX` in `apple/Config.xcconfig` sets every bundle ID and the App Group. On the Mac the App Group is `TEAMID.<BUNDLE_PREFIX>.screenbee`.
- iPhone tests: `cd apple && xcodebuild test -project ScreenBee.xcodeproj -scheme ScreenBee -destination 'platform=iOS Simulator,name=iPhone 17e'`
- Android tests: `cd android && ./gradlew testDebugUnitTest`

```
apple/ScreenBee/          App: Gallery, My Widgets, Settings, editor, calendar
apple/ScreenBeeWidgets/   Widget extension, one widget per type
apple/Mac/                Mac app and widget settings
apple/Shared/Core/        Setups, styles, hand-drawn shapes, storage
apple/Shared/Plugins/     One folder per widget type
apple/ScreenBeeTests/     Tests
android/                  Android app (Kotlin, Jetpack Compose) and widgets (Glance)
Design/                   Colours and icons shared by both
```

**Add a widget type:** on iPhone and Mac, make a `WidgetPlugin` in `apple/Shared/Plugins/<Name>/`, list it in `Plugins.all` (`apple/Shared/Core/Plugin.swift`), then add its file in `apple/ScreenBeeWidgets/Plugins/` and the widget bundle. On Android, add it in `android/app/src/main/java/com/namanaryan/screenbee/plugins/` and register a receiver in `AndroidManifest.xml`.

</details>
