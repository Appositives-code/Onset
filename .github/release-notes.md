Onset 3.0.2 makes the notch much smoother, clears the Lock Screen, and adds live wallpaper and Face Unlock. For the Mac app; the Windows app has not changed.

## What's new

- **A smoother notch**: it opens by itself when the pointer reaches it, measured at 60 frames a second on a 2019 Intel MacBook Pro, with every page in a row inside the box
- **Lock Screen**: no dark patch. Only the time, the cover, the player and larger lyrics, beside the cover or under it. The player is real glass: clear, soft or frosted
- **AirDrop**: the whole right side of the screen, with a light that takes the file in and a ripple when you send and receive. Sending has not been tried between two devices yet, and AirDrop's own window is one button away
- **Face Unlock**: approve installs, updates, removals and other steps in Onset with a look and a blink. macOS's own password windows still need your password. It has been checked with drawn faces and simulated camera pictures, not yet with people at the camera
- **Live wallpaper**: your own video on the desktop and the Lock Screen
- **Desktop weather**: snow, rain and more, falling over your wallpaper
- **Settings**: the whole window is one sheet of glass
- **Removed**: sending files through a phone's browser

This version has not been run on an Apple silicon Mac yet, so please report what doesn't work.

Everything else is in [CHANGELOG.md](https://github.com/Appositives-code/Onset/blob/main/CHANGELOG.md).

## Install

Open Terminal, paste this and press Return. It checks the download against GitHub's checksum, and macOS shows no warning this way:

```bash
curl -fsSL https://raw.githubusercontent.com/Appositives-code/Onset/main/install.sh | bash
```

Prefer a download? `Onset-Apple-silicon.dmg` is for Macs with an M chip, `Onset-Intel.dmg` for Macs with an Intel processor, and `Onset.dmg` runs on both.

**Using 2.0 or later?** Onset offers this update in Settings and keeps your settings. This is the first update signed with the same certificate as the one before it, so coming from 3.0.1 macOS should keep your permissions. Coming from an older version, it asks one last time.

**Windows**: the Windows app has not changed since 2.0, so there is nothing to update. New here? Get it from the [2.0 release](https://github.com/Appositives-code/Onset/releases/tag/v2.0).
