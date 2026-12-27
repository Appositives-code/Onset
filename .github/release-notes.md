Onset 3.0.8 brings music back to the notch, shows your notifications there, and turns the assistant into a real spoken conversation. For the Mac app; the Windows app has not changed.

## What's new

- **Music in the notch.** The player and the shelf each have a tab, and one button opens Onset
- **Notifications in the notch.** They come out of the notch, and the Mac's own banners stay away. Click one to open it, or swipe it up. Those with buttons to answer still appear at the top right
- **An assistant you talk to.** With Gemini, it listens the moment you open it, answers right away, and you can talk over it. Ollama can't listen or speak, so there you type
- **Clearer glass.** The open notch melts from black into bare glass, with whatever lies under it showing through
- **Headphones in 3D.** They turn in the notch again when they connect, drawn beforehand so they cost your Mac next to nothing
- **Depth on the Lock Screen.** Whoever stands out in your live wallpaper stands in front of the clock, as on a phone
- **Lyrics in time.** Each line comes at its own moment and glides, and nothing jumps between two songs
- **A new Lock Screen clock** in tall, narrow numbers, with thin, round and serif ones to choose from
- **Lighter.** Snow and rain have far fewer moving parts, and Onset takes most of its readings only while you look at them
- **Keep Awake** also works while the Mac is locked, with the lid open

The live conversation follows Google's documentation, and its checks ran against a stand-in for Google. It has not been tried with a real key yet.

This version has not been run on an Apple silicon Mac yet.

Everything else is in [CHANGELOG.md](https://github.com/Appositives-code/Onset/blob/main/CHANGELOG.md).

## Install

Open Terminal, paste this and press Return. It checks the download against GitHub's checksum, and macOS shows no warning this way:

```bash
curl -fsSL https://raw.githubusercontent.com/Appositives-code/Onset/main/install.sh | bash
```

Prefer a download? `Onset-Apple-silicon.dmg` is for Macs with an M chip, `Onset-Intel.dmg` for Macs with an Intel processor, and `Onset.dmg` runs on both.

**Using 2.0 or later?** Onset offers this update in Settings and keeps your settings. Coming from 3.0.1 or later, macOS should keep your permissions. Coming from 3.0.2 or older, it may ask for your keychain password one last time.

**Windows**: the Windows app has not changed since 2.0, so there is nothing to update. New here? Get it from the [2.0 release](https://github.com/Appositives-code/Onset/releases/tag/v2.0).
