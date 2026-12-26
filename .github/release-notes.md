Onset 3.0.5 brings live wallpapers, an assistant, a new Face Unlock and a new settings window. For the Mac app; the Windows app has not changed.

## What's new

- **An assistant.** Press Control, Option and A, say what you want, and it happens. Connect Claude or ChatGPT with your own key, or a free model on your Mac with Ollama
- **Face Unlock is back**, built again on glance and a new face model. It knows you from the front and the sides, and nothing freezes. A good video of you could still fool it
- **New settings**: a mountain at dusk with the time behind its peak, and everything a tab away on clear glass
- **Live wallpapers** on the desktop and the Lock Screen: real footage, or a whole folder of your own videos. Point at one to preview it, with nothing saved
- **Snow, rain and six more** over your wallpaper
- **Both wheels** are clear glass, and the **AirDrop light** plays only when something is sent or arrives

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
