Onset 3.0.3 fixes the buttons in the notch, which did not answer clicks in 3.0.2, and lets your face open your Mac. For the Mac app; the Windows app has not changed.

## What's new

- **The notch's buttons work again.** In 3.0.2 an invisible layer over the default glass style caught every click. If your notch looked dead, this is the update to get
- **Face Unlock on the Lock Screen**: look at your Mac and Onset types your password. It also fills in macOS's password windows after one click. The scan is faster, larger and tells you what to do. Off until you add your face and save your password. It has been checked with drawn faces, portraits and simulated camera pictures, not yet by people at a real Lock Screen, so please report what doesn't work. Touch ID and typing always keep working
- **Settings**: half as many places in the sidebar, in black that melts into glass
- **Updates**: after this one, macOS no longer asks for your keychain password when Onset updates
- **Removed**: live wallpaper, desktop weather and the wallpaper browser. An app of their own may come later. Your old picture comes back, and the copy Onset kept of your video goes to the Trash

This version has not been run on an Apple silicon Mac yet.

Everything else is in [CHANGELOG.md](https://github.com/Appositives-code/Onset/blob/main/CHANGELOG.md).

## Install

Open Terminal, paste this and press Return. It checks the download against GitHub's checksum, and macOS shows no warning this way:

```bash
curl -fsSL https://raw.githubusercontent.com/Appositives-code/Onset/main/install.sh | bash
```

Prefer a download? `Onset-Apple-silicon.dmg` is for Macs with an M chip, `Onset-Intel.dmg` for Macs with an Intel processor, and `Onset.dmg` runs on both.

**Using 2.0 or later?** Onset offers this update in Settings and keeps your settings. Coming from 3.0.1 or later, macOS should keep your permissions. It may ask for your keychain password one last time.

**Windows**: the Windows app has not changed since 2.0, so there is nothing to update. New here? Get it from the [2.0 release](https://github.com/Appositives-code/Onset/releases/tag/v2.0).
