Onset 3.2.0 gives the assistant a name, Orson, and lets it carry whole jobs through in your apps. For the Mac app; the Windows app has not changed.

## What's new

- **Whole jobs after one yes.** Say "open YouTube, scroll a little and play any video". Orson says what it will do, waits for your yes, and goes on until it is done. Say "stop" and it stops
- **It sees web pages.** In Chrome and browsers like it, the assistant saw only the toolbar. Now it reads the whole page
- **More apps.** It works in Finder, Notes, Spotify, Obsidian and others, and opens a window by itself when an app has none. It can look at apps that don't describe themselves, and click, drag, right-click and scroll in them
- **Installing apps.** It gets an app from its maker and puts it into Applications after macOS has checked it. Apps Apple hasn't checked are refused, and only you type your password
- **It still asks again** before it sends, buys, deletes, accepts or installs anything, and before every step in System Settings and Terminal. It never touches password fields

Memory is the same as in 3.1.0, measured on a 16-inch MacBook Pro with an Intel chip.

When you let Orson work in an app, the words in that app's window go to Google or Ollama, whichever you connected, and a picture of that window when it has to look. The rest of your screen is never in the picture.

Reading, clicking, typing and scrolling were tested in real apps, YouTube included, but by a script: Orson has not been tried with a real key yet, and neither have its pictures of windows. This version has not been run on an Apple silicon Mac yet.

Everything else is in [CHANGELOG.md](https://github.com/Appositives-code/Onset/blob/main/CHANGELOG.md).

## Install

Open Terminal, paste this and press Return. It checks the download against GitHub's checksum, and macOS shows no warning this way:

```bash
curl -fsSL https://raw.githubusercontent.com/Appositives-code/Onset/main/install.sh | bash
```

Prefer a download? `Onset-Apple-silicon.dmg` is for Macs with an M chip, `Onset-Intel.dmg` for Macs with an Intel processor, and `Onset.dmg` runs on both.

**Using 2.0 or later?** Onset offers this update in Settings and keeps your settings. Coming from 3.0.1 or later, macOS should keep your permissions. Coming from 3.0.2 or older, it may ask for your keychain password one last time.

**Windows**: the Windows app has not changed since 2.0, so there is nothing to update. New here? Get it from the [2.0 release](https://github.com/Appositives-code/Onset/releases/tag/v2.0).
