# Onset

Onset turns the top of your Mac's screen into a place for music, messages, files and quick controls. It also converts files, launches apps, shows real temperatures, cleans up and uninstalls apps completely. It works on Macs with or without a notch.

![Onset open, showing music and the date](docs/now.png)

## What it does

**In the notch**
- Music from any app, with artwork, scrubbing and track controls
- Notifications from Mail, Messages and other apps, plus unread counts
- Battery percentage, time left, charging and low battery
- Volume, brightness and keyboard light indicators
- A month calendar with your events, and a button that joins video meetings
- Shuffle, repeat and a picker for where sound plays
- Bluetooth devices, Focus changes, and cards on the Lock Screen
- A shelf for files, clipboard history and a timer
- Switches for dark mode, microphone, keep awake, screenshot and display

**Converter**
- Hold Shift while dragging a file to convert it, Command for tools, or Control for file actions
- Images, PDFs, documents, subtitles, sound and video, all converted on your Mac
- 26 tools, such as crop and redact, remove background, merge PDFs, read text and trim
- WebP, more video formats, Crop video and Sound to video need FFmpeg, which you install yourself

**Launcher**
- Command, Shift and Space opens every app, with search, pages and folders
- Your own grid, background, shortcut and hot corner, plus layout backups

**Appearance**
- Solid, gradient, clear glass or frosted looks for the notch, launcher, menu bar layer, Dock layer and Onset's window
- Size, corners, outline, motion, volume style, waveform and tab order
- Dock size, position and hiding, and menu bar spacing

**Optional tools**, each off until you turn it on
- Windows: layouts, edge snapping, drag from anywhere, a window switcher and Dock previews
- Input: smooth or reversed scrolling, mouse buttons, a Super key, snippets, and filters for worn keys and buttons
- Clipboard: a searchable window with pins, plain paste, clean links, cut and paste in Finder
- Sound: volume, boost and output for each app, output switching, device priority, microphone mute
- Displays and energy: brightness for external monitors, extra XDR brightness, keep awake rules
- Capture: screenshots, scrolling pages, markup, backgrounds, recording to video or GIF, text and QR codes, colors
- Everyday: a command bar, radial menu, scratchpad, cleaning mode, camera check, app updates, Homebrew, ports and processes
- Notch and menu bar: live readings, alerts, lyrics, downloads, AI agent usage and a small companion

**In the window**
- CPU, GPU, memory, storage, network and power use, with the busiest apps
- Every temperature sensor the Mac reports, to a tenth of a degree
- Quiet, Balanced and Full power modes, with fan and graphics control
- A cleaner for caches, logs, developer files, old installers and the Trash
- An uninstaller that finds an app's leftover files and moves everything to the Trash

![The Moonlight look](docs/moonlight.png)
![A message](docs/message.png)

## Install

Version 2.0, described here, is still being tested. The download is version 1.1, which has fewer features and an earlier name and icon.

1. Download `Onset.dmg` from Releases and open it.
2. Drag Onset to Applications.
3. Open it. Onset is not notarized by Apple, so macOS blocks the first launch. If you trust it, allow it in System Settings, Privacy & Security.

Requires macOS 14 or later.

## Permissions

Each one is optional and only affects the feature beside it.

| Permission | Used for |
| --- | --- |
| Accessibility | Notifications, unread counts, the volume and brightness keys, the layer behind the Dock, and the window, mouse and keyboard tools |
| Screen Recording | Screenshots, recording, window previews, text from the screen and watching an area |
| Camera and microphone | The camera check, and recording your voice if you turn that on |
| Calendar | Upcoming events |
| Automation | New files in Finder and emptying the Trash |
| System audio | The live waveform, the volume mixer, and the Mac's sound in screen recordings |
| Full Disk Access | Focus changes, the Trash, and removing protected leftovers |
| Administrator password | Installing the performance helper, and removing system-wide files |

macOS asks for Accessibility access again after each update, because builds are not signed with an Apple developer certificate.

## Privacy

Onset has no analytics and no account. Notifications stay in memory. Clipboard history does too, unless you choose to keep it between launches, which stores it encrypted.

By default the only network request is the update check, which asks GitHub for the latest release once a day. You can turn it off in Settings. These connect only when you use them:

| Tool | Contacts | Sends |
| --- | --- | --- |
| Lyrics | lrclib.net | The song's title, artist, album and length |
| App updates | Each app's own update address and the App Store | The app's identifier, for App Store apps |
| Homebrew | Homebrew's servers | The packages you search or install |
| Speed test | Apple | Test data |

## Build it yourself

You need Apple's command line tools (`xcode-select --install`). There are no other dependencies.

```bash
bash build.sh                  # builds build/Onset.app for Intel and Apple silicon
bash check.sh build/Onset.app   # runs the checks (ROUNDS=5 repeats them)
bash make-dmg.sh               # packs Onset.dmg into the folder above
```

`ARCHS=x86_64 OPT=-Onone bash build.sh` makes a quicker build for testing.

## Publish an update

1. Raise both `CFBundleShortVersionString` and `CFBundleVersion` in `Info.plist`.
2. Build, check and pack.
3. Create a GitHub release tagged with the version, such as `v2.0`, and attach `Onset.dmg`.

Installed copies find it, verify its checksum and replace themselves, keeping all settings. If you fork Onset, put your own `owner/name` in `.repository`.

## How the parts fit

| Folder | Contents |
| --- | --- |
| `Sources/App` | The app, in SwiftUI and AppKit |
| `Sources/CSMC` | Sensor access and small bridges to system features |
| `Sources/Media` | Reads what is playing, loaded through the system's Perl |
| `Sources/Helper` | The administrator helper. It accepts a fixed list of commands and never runs a shell |

## Good to know

- Onset uses some private macOS interfaces, for media, brightness, dark mode and the Lock Screen. A macOS update could break them, and they rule out the Mac App Store.
- Fan control is Intel only. Fans return to automatic if Onset quits, or if the CPU reaches 92°C.
- Development and testing happened on an Intel MacBook Pro. The Apple silicon build is untested.
- The internal identifier is `app.cove.Cove`, from the app's first name. It stays that way so updates keep people's settings.

## License

[MIT](LICENSE)
