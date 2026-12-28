Onset 3.2.1 makes Orson, the assistant, ask far less. For the Mac app; the Windows app has not changed.

## What's new

- **No question before every job.** Orson gets on with what you ask. It asks first only for sensitive things: before it sends, posts, buys, deletes, accepts or installs anything, changes a system setting, or runs a command in Terminal
- **Everyday things need no yes.** Making and moving files, calendar events, closing apps, new lines in notes and moving around in System Settings
- **Still careful with strangers' words.** After it has read a page or a message, it asks before opening an unusual web address. It never touches password fields, and "stop" stops it
- **Macs with an M chip** have a second way to read temperatures, for chips whose sensors have new names

Orson knows most sensitive buttons by the words on them, so watch it the first few times: a button with an unusual name may not be recognized.

Orson has not been tried with a real key yet, and this version has not been run on an Apple silicon Mac yet.

Everything else is in [CHANGELOG.md](https://github.com/Appositives-code/Onset/blob/main/CHANGELOG.md).

## Install

Open Terminal, paste this and press Return. It checks the download against GitHub's checksum, and macOS shows no warning this way:

```bash
curl -fsSL https://raw.githubusercontent.com/Appositives-code/Onset/main/install.sh | bash
```

Prefer a download? `Onset-Apple-silicon.dmg` is for Macs with an M chip, `Onset-Intel.dmg` for Macs with an Intel processor, and `Onset.dmg` runs on both.

**Using 2.0 or later?** Onset offers this update in Settings and keeps your settings. Coming from 3.0.1 or later, macOS should keep your permissions. Coming from 3.0.2 or older, it may ask for your keychain password one last time.

**Windows**: the Windows app has not changed since 2.0, so there is nothing to update. New here? Get it from the [2.0 release](https://github.com/Appositives-code/Onset/releases/tag/v2.0).
