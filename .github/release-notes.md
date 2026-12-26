Onset 3.0.4 takes Face Unlock out. For the Mac app; the Windows app has not changed.

## What's new

- **Face Unlock is gone.** It was slow, froze while adding a face, and an ordinary camera can't tell a person from a good photo. Touch ID and your password open your Mac as always
- **What it saved is deleted.** The first time this version starts, it removes the face and the Mac password Onset may have kept in your keychain
- **Locked apps**, filling in macOS's password windows and asking for your face before a step went with it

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
