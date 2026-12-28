# Onset

Onset puts your music and a shelf for your files at the top of your Mac's screen, and messages and quick controls one click away. It also converts files, launches apps, shows real temperatures, cleans up and uninstalls apps completely. It works on Macs with or without a notch.

![The open notch, with the player and a tab for the shelf](docs/notch.png)

![The Today page: music, timer, calendar, clipboard and quick tools](docs/today.jpg)

## What it does

**In the notch**
- A shelf on its own tab: drop files on it, and drag them out again wherever you need them
- A player for songs and videos from any app, with the cover, scrubbing and track controls. The resting notch shows the cover and moving bars while something plays
- Your notifications, in place of the Mac's own banners, in full screen too. Click one to open it, or swipe it up
- Headphones that turn in 3D when they connect, with their batteries
- A right click opens Onset or quits it. With nothing playing the notch is plain black

**On the Today page**
- Music from any app, with artwork, scrubbing, track controls, words in time and what plays next
- Notifications from Mail, Messages and other apps
- A month calendar with your events, and a button that joins video meetings
- Timer, stopwatch and focus rounds, clipboard history, volume mixer and weather
- Switches for dark mode, microphone, keep awake, screenshot and display

**Around your Mac**
- The song on the Lock Screen with its words, in three looks, and album covers that move
- The day and the time on your wallpaper and the Lock Screen, with whoever stands out in the picture in front of them. Ten styles, or your own words in any font on your Mac. One switch turns it off
- AirDrop from the side of the screen: swipe a file there and let go on someone nearby
- Alerts only when they matter, such as a low battery, heat or a finished timer

**Assistant**
- Press a key, type or say what you want, and Onset does it: write an email, open or quit an app, add an event, find a file, set a timer, control the music, or run any Onset tool
- Connect Gemini or Ollama with your own key, and choose the model. Both work on their own computers, so there is nothing to download and your Mac stays quick
- With Gemini you talk: it listens as soon as it opens, answers aloud, and you can talk over it. With Ollama you type
- It is called Orson, and does whole jobs in your apps: it reads the window or looks at it, clicks, types, scrolls, drags, uses menus, and makes, moves or trashes files. It gets on with what you ask, and asks first only for sensitive things: sending, posting, buying, deleting, accepting, installing, changing a system setting or running a command
- It installs apps from a download, after macOS has checked them and you have said yes
- It never reads or fills in password fields, and stays out of password apps

**Converter**
- Hold Shift while dragging a file to convert it, Command for tools, or Control for file actions
- Images, PDFs, documents, subtitles, sound and video, all converted on your Mac
- 26 tools, such as crop and redact, remove background, merge PDFs, read text and trim
- WebP, more video formats, Crop video and Sound to video need FFmpeg, which you install yourself

**Launcher**
- Command, Shift and Space open a wheel around the pointer with the apps you choose
- Or a grid of every app, with search, pages, folders and layout backups
- Your own background and shortcut

**Appearance**
- Solid, gradient, clear glass or frosted looks for the notch, launcher, menu bar layer, Dock layer and Onset's window
- Size, corners, outline and motion
- A Dock and menu bar color that follows your wallpaper
- Dock size, position and hiding, and menu bar spacing
- Live wallpapers on the desktop and the Lock Screen, where the subject stands in front of the clock: a small gallery of real footage, one video of yours, or a whole folder
- Snow, rain, a storm, autumn leaves, blossom, fireflies, bubbles or confetti over your wallpaper

**Optional tools**, 18 in all, each off until you turn it on
- Window layouts: halves, thirds, quarters and sixths with a shortcut
- Clipboard: a searchable window for text, pictures and files you copied, with pins
- Sound: volume, boost, tone and output for each app, and a key that mutes every microphone
- Displays and energy: brightness for external monitors, an off switch for each display, keep awake rules
- Capture: screenshots, scrolling pages, markup, backgrounds, watermarks, recording to video, GIF or sound, text and QR codes, colors
- Everyday: a command bar with your own scripts, app updates and processes
- Menu bar and Today page: live readings, lyrics, downloads, weather and moving covers
- Games: Onset steps aside while one is in front, and comes back after

Onset never catches or changes what your mouse and keyboard do. It has no mouse or keyboard tools.

**In the window**
- CPU, GPU, memory, storage, network and power use, with the busiest apps
- Every temperature sensor the Mac reports, to a tenth of a degree
- Quiet, Balanced and Full power modes, with fan and graphics control on Intel and High Power Mode on Macs that have it
- Fans that keep the CPU between two temperatures you choose, on Intel
- A cleaner for caches, logs, developer files, old installers, old files from chats and the Trash. It moves everything to the Trash first
- An uninstaller that finds an app's leftover files and moves everything to the Trash

![A song on the Lock Screen](docs/lock.png)
![AirDrop on the side of the screen, with a ripple as a file is sent](docs/airdrop.png)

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
| Accessibility | Notifications, letting the assistant work in your apps, unread counts, the layer behind the Dock, window layouts, menu commands and pasting for you |
| Screen Recording | Screenshots, recording, text from the screen, and letting the assistant look at an app |
| Microphone | Speaking to the assistant, and recording your voice if you turn that on |
| Calendar | Upcoming events, and adding the ones you ask the assistant for |
| Automation | Controlling Music and Spotify, and emptying the Trash |
| Bluetooth | Headphones and other devices, and their batteries |
| Location | The weather where you are, if you choose that over a town |
| Notifications | Onset's own alerts while the island can't be seen |
| System audio | The live waveform, the volume mixer, and the Mac's sound in screen recordings |
| Full Disk Access | Focus changes, the Trash, and removing protected leftovers |
| Administrator password | Installing the performance helper, and removing system-wide files |

macOS ties these to who signed an app. Since 3.0.1, Onset is signed with its own certificate, so they stay after an update. Coming from an older version, macOS asks one last time.

## Privacy

Onset has no analytics and no account. Notifications stay in memory. Clipboard history does too, unless you choose to keep it between launches, which stores it encrypted. A key for the assistant is kept there as well, and never in an exported settings file.

By default the only network request is the update check, which asks GitHub for the latest release once a day. You can turn it off in Settings. These connect only when you use them:

| Tool | Contacts | Sends |
| --- | --- | --- |
| Lyrics | lrclib.net | The song's title, artist, album and length |
| Weather | open-meteo.com | The town you choose, or your approximate or exact location |
| App updates | Each app's own update address and the App Store | The app's identifier, for App Store apps |
| Assistant | Google or Ollama, whichever you connect | What you ask, and what it looks up to answer, such as events or file names. When you let it work in an app, also the words and buttons in that app's window, and a picture of that window when it has to look. In a call with Gemini it sees that window live until the job is done, at most one picture a second |
| Live wallpapers | The National Park Service, ESO, ESA/Webb and ESA/Hubble, for the ones you look at or choose. | Nothing about you |
| Speaking to the assistant | Google | Everything the microphone hears while the call is on, until you hang up or mute it, and which languages your Mac is set to |
| Speed test | Apple | Test data |
| Apple's moving covers | Apple Music's website | The artist and album |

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

- Onset uses some private macOS interfaces: what is playing, brightness, dark mode, the Lock Screen, sensors and fans, the clearest glass, noticing a bright page behind the notch, the list of people nearby for AirDrop, disconnecting a display, and Apple's own moving covers. Each has a switch or a plainer fallback. A macOS update could break them, and they rule out the Mac App Store.
- If Onset stops while a display is off, a small guard process turns the display back on.
- Fan control is Intel only. Fans return to automatic if Onset quits or crashes, if the Mac sleeps, or if the CPU reaches 92°C.
- Development and testing happened on an Intel MacBook Pro. The Apple silicon version is compiled and checked, but it has not been run on an Apple silicon Mac yet.
- The internal identifier is `app.cove.Cove`, from the app's first name. It stays that way so updates keep people's settings.

## License

[MIT](LICENSE)

The live wallpapers in the gallery are by the US National Park Service (public domain) and by ESO, ESA/Webb and ESA/Hubble (CC BY 4.0, changed so that they loop, without sound). Each one names its maker in the app, and `Sources/Art/Live.json` lists them all.


