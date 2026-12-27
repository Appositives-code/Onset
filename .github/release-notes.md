Onset 3.0.9 is much lighter on your Mac, puts text on your wallpaper, and makes the notch shorter. For the Mac app; the Windows app has not changed.

## What's new

- **Much lighter.** Onset's window over a live wallpaper went from 70 to 80% of the graphics chip to about 2%, and the Lock Screen with a live wallpaper, the player and lyrics from about 65% to about 11%. It looks the same. Measured on a 16-inch MacBook Pro with an Intel chip
- **Text on your wallpaper.** The day, the time or your own words, on the desktop and the Lock Screen, in any font on your Mac and in clear glass, with whoever stands out in the picture in front of them. Turn it on under Wallpapers
- **A shorter notch.** The tabs moved up beside the title. Right-click the notch to open Onset or quit it, and it closes the moment the pointer leaves
- **No more jump** in the size of the notch and the Lock Screen as they appear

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
