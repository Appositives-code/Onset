Onset 3.0.1 brings a notch the size of a real one, a rebuilt face curtain, and an update made for your Mac's chip. For the Mac app; the Windows app has not changed.

## What's new

- **Its own certificate**: macOS asks for your permissions one last time after this update, and later updates keep them
- **For your chip**: one version for Apple silicon and one for Intel. Onset and the command below pick the right one
- **The notch**: plain black and life-size on every display. It opens when you click it
- **The player**: a calmer layout, no color from the album cover unless you switch it on, and a fix for the cover missing from the Lock Screen
- **AirDrop at the edge**: swipe a file to the side of the screen and let go on someone nearby. Sending has not been tried between two devices yet, and AirDrop's own window is one button away
- **Face curtain**: rebuilt, so it can learn your face and notice a blink again. It refuses photos more strictly and says what would help. It has been checked with drawn faces and simulated camera pictures, not yet with people at the camera
- **Apple silicon**: fixes for the power modes, temperatures and gestures. This version has not been run on an Apple silicon Mac yet, so please report what doesn't work
- **Hello**: a handwritten greeting, in one flowing line, inside the notch when you set it up

Everything new in 3.0 is in [CHANGELOG.md](https://github.com/Appositives-code/Onset/blob/main/CHANGELOG.md).

## Install

Open Terminal, paste this and press Return. It checks the download against GitHub's checksum, and macOS shows no warning this way:

```bash
curl -fsSL https://raw.githubusercontent.com/Appositives-code/Onset/main/install.sh | bash
```

Prefer a download? `Onset-Apple-silicon.dmg` is for Macs with an M chip, `Onset-Intel.dmg` for Macs with an Intel processor, and `Onset.dmg` runs on both.

**Using 2.0 or later?** Onset offers this update in Settings and keeps your settings. macOS asks for its permissions one last time after this update.

**Phones**: coming from 2.x, scan the new code once, because transfers are now encrypted.

**Windows**: the Windows app has not changed since 2.0, so there is nothing to update. New here? Get it from the [2.0 release](https://github.com/Appositives-code/Onset/releases/tag/v2.0).
