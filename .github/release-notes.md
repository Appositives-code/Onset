Onset 3.1.0 puts the time behind whoever is in your wallpaper, gives you an assistant that can work in your apps, and keeps the notch in sight on every desktop. For the Mac app; the Windows app has not changed.

## What's new

- **Words behind your wallpaper.** The day and the time stand on your wallpaper and your Lock Screen by themselves, with the character, car or mountain in front of them. Ten styles to pick from, or make your own. One switch under Wallpapers turns it off
- **An assistant that does things.** A small glass pill that can read a window, click, type, use menus and handle files. It says exactly what it will do and waits for your yes before each task, and never touches password fields. "Write an email" now writes one instead of only opening Mail
- **The notch stays.** It is on every desktop and over full-screen apps, and music is its first tab
- **Notifications only in the notch.** The Mac's own banners stay away in full screen too
- **Your wallpaper everywhere.** Onset's window always shows it, and the Dock and menu bar can take a color that fits it
- **Lock Screen.** With the cover on the left and the lyrics on the right, the cover also fills the background, blurred

All of this costs about the same as 3.0.9: 0.35% of one processor core at rest, and as much of the graphics chip as before. Memory is about 105 MB after use and 150 to 170 MB at its highest, where 3.0.9 reached 130 to 140 MB. Measured on a 16-inch MacBook Pro with an Intel chip.

When you let the assistant work in an app, the words in that app's window go to Google or Ollama, whichever you connected.

The assistant's work in apps passed its own checks, but has not been tried with a real key yet. This version has not been run on an Apple silicon Mac yet.

Everything else is in [CHANGELOG.md](https://github.com/Appositives-code/Onset/blob/main/CHANGELOG.md).

## Install

Open Terminal, paste this and press Return. It checks the download against GitHub's checksum, and macOS shows no warning this way:

```bash
curl -fsSL https://raw.githubusercontent.com/Appositives-code/Onset/main/install.sh | bash
```

Prefer a download? `Onset-Apple-silicon.dmg` is for Macs with an M chip, `Onset-Intel.dmg` for Macs with an Intel processor, and `Onset.dmg` runs on both.

**Using 2.0 or later?** Onset offers this update in Settings and keeps your settings. Coming from 3.0.1 or later, macOS should keep your permissions. Coming from 3.0.2 or older, it may ask for your keychain password one last time.

**Windows**: the Windows app has not changed since 2.0, so there is nothing to update. New here? Get it from the [2.0 release](https://github.com/Appositives-code/Onset/releases/tag/v2.0).
