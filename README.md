# Onset

Onset turns the top of your Mac's screen into a place for music, messages, files and quick controls. It also converts files, launches apps, shows real temperatures, cleans up and uninstalls apps completely. It works on Macs with or without a notch.

![The notch open, playing music](docs/now.png)

## What it does

**In the notch**
- Music from any app, with artwork, scrubbing, track controls, words in time and what plays next
- Notifications from Mail, Messages and other apps, plus unread counts
- Battery percentage, time left, charging and low battery
- Volume, brightness and keyboard light indicators
- A month calendar with your events, and a button that joins video meetings
- Shuffle, repeat and a picker for where sound plays
- Bluetooth devices, Focus changes, and the song on the Lock Screen with its words
- A shelf for files, clipboard history and a timer
- Switches for dark mode, microphone, keep awake, screenshot and display
- Weather, coding agents, focus rounds, and two things at once
- Album covers that move, with whoever is on them standing in front
- AirDrop from the side of the screen: swipe a file there and let go on someone nearby

**Assistant**
- Press a key, type or say what you want, and Onset does it: write an email, open or quit an app, add an event, find a file, set a timer, control the music, or run any Onset tool
- Connect Claude, ChatGPT or Gemini with your own key, or a free model on your Mac with Ollama, and choose the model
- It never sends an email itself, and asks before it quits an app or changes your calendar

**Converter**
- Hold Shift while dragging a file to convert it, Command for tools, or Control for file actions
- Images, PDFs, documents, subtitles, sound and video, all converted on your Mac
- 26 tools, such as crop and redact, remove background, merge PDFs, read text and trim
- WebP, more video formats, Crop video and Sound to video need FFmpeg, which you install yourself

**Launcher**
- Control and Command together open a wheel around the pointer with the apps you choose
- Or a grid of every app, with search, pages, folders and layout backups
- Your own background, shortcut and hot corner

**Appearance**
- Solid, gradient, clear glass or frosted looks for the notch, launcher, menu bar layer, Dock layer and Onset's window
- Size, corners, outline, motion, volume style, waveform and tab order
- Dock size, position and hiding, and menu bar spacing
- Live wallpapers on the desktop and the Lock Screen: a small gallery of real footage, one video of yours, or a whole folder
- Snow, rain, a storm, autumn leaves, blossom, fireflies, bubbles or confetti over your wallpaper

**Optional tools**, 75 in all, each off until you turn it on
- Windows: layouts, edge snapping, drag from anywhere, a window switcher and Dock previews
- Input: smooth or reversed scrolling, mouse buttons, a Super key, snippets, and filters for worn keys and buttons
- Clipboard: a searchable window with pins, plain paste, clean links, cut and paste in Finder
- Links that expire: share a file by link for ten minutes, an hour, a day or a week, on your own Wi-Fi or through your own storage
- Sound: volume, boost and output for each app, output switching, device priority, microphone mute
- AirPlay for one app, while everything else keeps playing on the Mac
- Displays and energy: brightness for external monitors, extra XDR brightness, keep awake rules
- An off switch for each display, while the others stay on
- Face Unlock: look at the Lock Screen and your Mac opens
- Fill in macOS's password windows with a click and a look, and approve steps in Onset the same way
- Capture: screenshots, scrolling pages, markup, backgrounds, watermarks, recording to video, GIF or sound, zoom on clicks, text and QR codes, colors
- Everyday: a command bar with your own scripts, radial menu, scratchpad, new files in Finder, cleaning mode, camera check, app updates, Homebrew, ports and processes
- Notch and menu bar: live readings, alerts, lyrics, downloads, AI agent usage and a small companion

**In the window**
- CPU, GPU, memory, storage, network and power use, with the busiest apps
- Every temperature sensor the Mac reports, to a tenth of a degree
- Quiet, Balanced and Full power modes, with fan and graphics control on Intel and High Power Mode on Macs that have it
- Fans that keep the CPU between two temperatures you choose, on Intel
- A cleaner for caches, logs, developer files, old installers, old files from chats and the Trash. It moves everything to the Trash first
- An uninstaller that finds an app's leftover files and moves everything to the Trash

![A song on the Lock Screen](docs/lock.png)
![AirDrop on the side of the screen, with a ripple as a file is sent](docs/airdrop.png)
![A message](docs/message.png)

## Install

Open Terminal, paste this and press Return:

```bash
curl -fsSL https://raw.githubusercontent.com/Appositives-code/Onset/main/install.sh | bash
```

It downloads the newest version for your Mac's chip from Releases, checks it against GitHub's checksum, puts Onset in Applications and opens it. You can read [install.sh](install.sh) first.

You can also download it yourself and drag Onset to Applications: `Onset-Apple-silicon.dmg` for an M chip, `Onset-Intel.dmg` for an Intel processor, or `Onset.dmg` for both. Onset is not notarized by Apple, so after a browser download macOS blocks the first launch. If you trust it, allow it in System Settings, Privacy & Security.

Later versions install from inside Onset and keep your settings.

Requires macOS 14 or later.

## Permissions

Each one is optional and only affects the feature beside it.

| Permission | Used for |
| --- | --- |
| Accessibility | Notifications, unread counts, the volume and brightness keys, the layer behind the Dock, the window, mouse and keyboard tools, and typing your password for Face Unlock |
| Screen Recording | Screenshots, recording, window previews, text from the screen and watching an area |
| Camera and microphone | The camera check, Face Unlock, speaking to the assistant, and recording your voice if you turn that on |
| Speech recognition | Turning what you say to the assistant into words |
| Calendar | Upcoming events, and adding the ones you ask the assistant for |
| Automation | Controlling Music and Spotify, new files in Finder and emptying the Trash |
| Bluetooth | Headphones and other devices, and their batteries |
| Location | The weather where you are, if you choose that over a town |
| Local network | Links that expire |
| Notifications | Onset's own alerts while the island can't be seen |
| System audio | The live waveform, the volume mixer, AirPlay for one app, and the Mac's sound in screen recordings |
| Full Disk Access | Focus changes, the Trash, and removing protected leftovers |
| Administrator password | Installing the performance helper, and removing system-wide files |

macOS ties these to who signed an app. Since 3.0.1, Onset is signed with its own certificate, so they stay after an update. Coming from an older version, macOS asks one last time.

## Privacy

Onset has no analytics and no account. Notifications stay in memory. Clipboard history does too, unless you choose to keep it between launches, which stores it encrypted. If you add your face, Onset keeps numbers that describe it in this Mac's keychain, and no picture. If you let it unlock your Mac, your Mac's password is in the keychain too, where macOS gives it only to Onset. A key for the assistant is kept there as well, and never in an exported settings file.

By default the only network request is the update check, which asks GitHub for the latest release once a day. You can turn it off in Settings. These connect only when you use them:

| Tool | Contacts | Sends |
| --- | --- | --- |
| Lyrics | lrclib.net | The song's title, artist, album and length |
| Weather | open-meteo.com | The town you choose, or your approximate or exact location |
| App updates | Each app's own update address and the App Store | The app's identifier, for App Store apps |
| Assistant | Anthropic or OpenAI, whichever you connect. With Ollama, nothing outside your Mac | What you ask, and what it looks up to answer, such as events or file names |
| Live wallpapers | The National Park Service, ESO, ESA/Webb and ESA/Hubble, for the ones you look at or choose. | Nothing about you |
| Speaking to the assistant | Apple, only for languages your Mac can't recognize by itself | Your voice while the microphone button is on |
| Homebrew | Homebrew's servers | The packages you search or install |
| Speed test | Apple | Test data |
| Apple's moving covers | Apple Music's website | The artist and album |
| Links through your storage | The storage you set up | The files you share, deleted when the link ends |

## Build it yourself

You need Apple's command line tools (`xcode-select --install`). There are no other dependencies.

```bash
bash build.sh                  # builds build/Onset.app for both chips, and one for each
bash check.sh build/Onset.app   # runs the checks (ROUNDS=5 repeats them)
bash make-dmg.sh               # packs the three disk images into the folder above
```

`ARCHS=x86_64 OPT=-Onone bash build.sh` makes a quicker build for testing.

## Sign it

macOS remembers permissions by who signed an app. Run this once:

```bash
bash certificate.sh            # makes a free certificate in your keychain, and offers a backup
```

`build.sh` uses it from then on, and macOS keeps Onset's permissions through every update. Without it, each version counts as a new app. Keep the backup safe and out of the repository: `bash certificate.sh restore <file>` brings it back on another Mac.

To let GitHub build releases, add two repository secrets: `ONSET_P12` (the backup file, from `base64 -i <file>`) and `ONSET_P12_PASSWORD`. Without them GitHub still builds the release, unsigned.

## Publish an update

1. Raise both `CFBundleShortVersionString` and `CFBundleVersion` in `Info.plist`.
2. Build, check and pack.
3. Create a GitHub release tagged with the version, such as `v2.0`, and attach `Onset.dmg`, `Onset-Apple-silicon.dmg` and `Onset-Intel.dmg`. Older versions of Onset only look for `Onset.dmg`.

Installed copies find it, verify its checksum and its signature, and replace themselves, keeping all settings. If you fork Onset, put your own `owner/name` in `.repository`.

## How the parts fit

| Folder | Contents |
| --- | --- |
| `Sources/App` | The app, in SwiftUI and AppKit |
| `Sources/CSMC` | Sensor access and small bridges to system features |
| `Sources/Media` | Reads what is playing, loaded through the system's Perl |
| `Sources/Helper` | The administrator helper. It accepts a fixed list of commands and never runs a shell |

## Good to know

- Onset uses some private macOS interfaces: what is playing, brightness, dark mode, the Lock Screen, trackpad touches, sensors and fans, Bluetooth power, headphone modes, pinching with a mouse, the clearest glass, noticing a bright page behind the notch, the list of people nearby for AirDrop, disconnecting a display, and Apple's own moving covers. Each has a switch or a plainer fallback. A macOS update could break them, and they rule out the Mac App Store.
- macOS has no way for an app to say "this is the right person". Face Unlock types your saved password for you after it has seen you, and only while the Mac is locked or in a password window that belongs to macOS. The first login after a restart, Apple Pay and `sudo` in Terminal still need you.
- An ordinary camera can't measure depth as an iPhone does. Onset turns away screens and glare around a face and waits until you blink or turn your head a little. That stops a printed photo, but a good video of you could still open your Mac. It was tested with photos of a few people, told apart by a wide margin, and not yet with many people. Close relatives who look alike, above all children, are the hardest.
- If Onset stops while a display is off, a small guard process turns the display back on.
- Fan control is Intel only. Fans return to automatic if Onset quits or crashes, if the Mac sleeps, or if the CPU reaches 92°C.
- Development and testing happened on an Intel MacBook Pro. The Apple silicon version is compiled and checked, but it has not been run on an Apple silicon Mac yet.
- The internal identifier is `app.cove.Cove`, from the app's first name. It stays that way so updates keep people's settings.

## License

[MIT](LICENSE)

The live wallpapers in the gallery are by the US National Park Service (public domain) and by ESO, ESA/Webb and ESA/Hubble (CC BY 4.0, changed so that they loop, without sound). Each one names its maker in the app, and `Sources/Art/Live.json` lists them all.

Face Unlock is built on [glance](https://github.com/jonnyoo/glance) by Jonathan Zhou (MIT, in `Sources/Glance`) and the [SFace](https://github.com/opencv/opencv_zoo/tree/main/models/face_recognition_sface) model from the OpenCV Zoo (Apache 2.0, in `Sources/Model`).
