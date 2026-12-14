<p align="center">
  <img src="website/public/assets/icon.png" width="128" height="128" alt="Syshot icon">
</p>

<h1 align="center">Syshot</h1>

<p align="center">
  <strong>⌘⇧3 for multiple monitors.</strong><br>
  A macOS menu bar app that screenshots only the display your mouse cursor is on.
</p>

<p align="center">
  <a href="https://syshot.2d1ksoft.com">Website</a> ·
  <a href="https://github.com/demirsedatdemir/syshot/releases/latest/download/Syshot.dmg">Download</a> ·
  <a href="README.tr.md">Türkçe</a>
</p>

<p align="center">
  <a href="https://github.com/demirsedatdemir/syshot/releases/latest"><img src="https://img.shields.io/github/v/release/demirsedatdemir/syshot" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-blue" alt="macOS 13 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license"></a>
</p>

## The problem

On a Mac with two or three displays, the built-in full-screen screenshot
shortcut (⌘⇧3) captures **every** display and saves one file per monitor.
macOS has no setting to capture only the active display, so you end up
deleting the extra files or reaching for ⌘⇧4 and dragging a selection.

Syshot fixes exactly that: press ⌘⇧3 and you get one screenshot, of the
monitor your pointer is on.

## Features

- **One screen, one file.** Press ⌘⇧3 and only the display under the pointer is captured.
- **The thumbnail you already know.** A preview appears in the bottom-right corner of that display:
  - leave it alone and the screenshot is saved after a few seconds,
  - click it to save and open,
  - drag it into an app or folder to drop the screenshot there *without* saving it,
  - swipe it away to save immediately.
- **Saves where macOS saves.** Screenshots go to your screenshot folder (Desktop unless you changed it).
- **Stays out of the way.** A menu bar icon, no Dock icon, starts at login.
- **Monitor brightness and volume from the keyboard** (optional, Apple silicon). Turn on
  **Control Monitors with Keyboard** and the keyboard's brightness and volume keys change an
  external monitor's own brightness and speaker volume, as if you had used its buttons.

## Install

1. Download [Syshot.dmg](https://github.com/demirsedatdemir/syshot/releases/latest/download/Syshot.dmg) (or pick a version from the [releases](https://github.com/demirsedatdemir/syshot/releases)).
2. Open it and drag **Syshot** onto **Applications**.
3. Open Syshot from Applications.
4. Allow **Screen Recording** when macOS asks
   (System Settings → Privacy & Security → Screen & System Audio Recording), then open Syshot again.

Requires macOS 13 or later. Runs on Apple silicon and Intel (monitor brightness and
volume control needs Apple silicon).

Release builds are signed with a Developer ID and notarized by Apple, so they
open without a Gatekeeper warning.

## Usage

| Action | How |
| --- | --- |
| Capture the display under the pointer | ⌘⇧3, or **Capture This Screen** in the menu |
| Capture from a script | `open syshot://capture` |
| Change a monitor's brightness | Brightness keys, with the pointer on that monitor |
| Change a monitor's volume | Volume and mute keys, while sound plays through that monitor |
| Finer brightness and volume steps | Hold ⌥⇧ with those keys |
| Start at login | **Launch at Login** in the menu (on by default) |
| Quit | **Quit Syshot** in the menu |

## How it works

- The display is picked by pointer position and captured with the system
  `screencapture` tool, so the image is exactly what macOS would produce.
- macOS's own ⌘⇧3 shortcut would fire as well, so Syshot turns it off while it
  runs and restores your setting when it quits. This uses an undocumented
  system call (`CGSSetSymbolicHotKeyEnabled`); it is session-only and never
  edits your preferences. ⌘⇧4 and ⌘⇧5 are not touched.
- **Control Monitors with Keyboard** is off until you turn it on in the menu.
  Brightness and volume are set over DDC/CI, the channel a monitor's own
  buttons use, through undocumented IOKit functions that only exist on Apple
  silicon. Catching the keys before macOS does needs **Accessibility** access,
  which Syshot asks for when you turn the feature on. Syshot looks only at the
  key code of each key press, to tell the brightness keys apart; nothing you
  type is read, kept or logged.
  - Brightness keys work on the monitor under the pointer. On the built-in
    display and Apple's own monitors, macOS handles them as usual.
  - Volume keys are only taken over when sound plays through a monitor whose
    volume macOS cannot set (DisplayPort and HDMI audio). With any other
    output (built-in speakers, headphones, AirPods) they work as usual.
  - Volume steps are small at the quiet end, where monitors are already
    loud: 0, 1, 2, 4, 6, 10, … 100. With ⌥⇧ they go one at a time there.
  - Mute sets the monitor's volume to 0 and restores it the next time.
  - Monitors behind many adapters and hubs (HDMI ports especially) and
    DisplayLink do not answer DDC. Their brightness keys dim the picture
    instead, through the display's gamma table: the backlight stays as it is,
    screenshots are not affected, and the level is remembered. The menu lists
    each monitor and what Syshot can control on it.
- A log is kept at `~/Library/Logs/syshot.log`.

## Build from source

Requires Xcode 15 or later.

```sh
make install   # build for this Mac, install into /Applications, launch
make app       # build/Syshot.app (universal, ad-hoc signed)
make dmg       # build/Syshot-<version>.dmg
make icon      # regenerate the app icon from Resources/MenuBarIcon.svg
```

Project layout:

```
Sources/syshot/
  App/       app delegate, menu bar item, localized strings
  Capture/   display resolution, screencapture, pending (unsaved) shots
  Preview/   the floating thumbnail
  Monitors/  DDC brightness and volume, key routing, the level indicator
  System/    global hot key, media key tap, system shortcut takeover, login item, log
Resources/   Info.plist, icons, localizations
scripts/     app bundle, DMG and icon builders
website/     the landing page at syshot.2d1ksoft.com
```

### Releasing

1. Update `VERSION` and `CHANGELOG.md`.
2. `make dmg`
3. Create a GitHub release and attach `build/Syshot-<version>.dmg`, plus a copy named
   `Syshot.dmg` so the "latest" download link keeps working.

To ship a notarized build, sign with a Developer ID and pass a `notarytool`
keychain profile:

```sh
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE=my-profile make dmg
```

## Credits

The display-resolution code is adapted from
[Better Shot](https://github.com/KartikLabhshetwar/better-shot) (BSD 3-Clause).
See [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).

## License

[MIT](LICENSE)
