# Onset

Onset turns the top of your Mac's screen into a place for music, messages, battery and quick controls. It also shows real temperatures, cleans up files and uninstalls apps completely. It works on Macs with or without a notch.

![Onset open, showing music, the date and battery](docs/now.png)

## What it does

**In the notch**
- Music from any app, with artwork, scrubbing and track controls
- Notifications from Mail, Messages and other apps, plus unread counts
- Battery percentage, time left, charging and low battery
- Volume, brightness and keyboard light indicators
- Calendar events, Bluetooth devices, Focus changes and the Lock Screen
- A shelf for files, clipboard history and a timer
- Switches for dark mode, microphone, keep awake, screenshot and display

**In the window**
- CPU, GPU, memory, storage, network and power use, with the busiest apps
- Every temperature sensor the Mac reports, to a tenth of a degree
- Quiet, Balanced and Full power modes, with fan and graphics control
- A cleaner for caches, logs, developer files, old installers and the Trash
- An uninstaller that finds an app's leftover files and moves everything to the Trash

![Activity](docs/activity.png)
![A message](docs/message.png)

## Install

1. Download `Onset.dmg` from Releases and open it.
2. Drag Onset to Applications.
3. Open it. Onset is not notarized by Apple, so macOS blocks the first launch. If you trust it, allow it in System Settings, Privacy & Security.

Requires macOS 14 or later.

## Permissions

Each one is optional and only affects the feature beside it.

| Permission | Used for |
| --- | --- |
| Accessibility | Notifications, unread counts, and the volume and brightness keys |
| Calendar | Upcoming events |
| Full Disk Access | Focus changes, the Trash, and removing protected leftovers |
| Administrator password | Installing the performance helper, and removing system-wide files |

macOS asks for Accessibility access again after each update, because builds are not signed with an Apple developer certificate.

## Privacy

Onset has no analytics and no account. Notifications and clipboard history stay in memory and are never saved. The only network request is the update check, which asks GitHub for the latest release once a day. You can turn it off in Settings.

## Build it yourself

You need Apple's command line tools (`xcode-select --install`). There are no other dependencies.

```bash
bash build.sh                  # builds build/Onset.app for Intel and Apple silicon
bash check.sh build/Onset.app   # runs the checks
bash make-dmg.sh               # packs Onset.dmg into the folder above
```

`ARCHS=x86_64 OPT=-Onone bash build.sh` makes a quicker build for testing.

## Publish an update

1. Raise both `CFBundleShortVersionString` and `CFBundleVersion` in `Info.plist`.
2. Build, check and pack.
3. Create a GitHub release tagged with the version, such as `v1.2`, and attach `Onset.dmg`.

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
