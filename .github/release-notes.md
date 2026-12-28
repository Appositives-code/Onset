Onset 3.2.2 makes Orson, the assistant, listen better and stay out of the way. For the Mac app; the Windows app has not changed.

## What's new

- **Listens better.** A short pause no longer ends your sentence, your first words are kept while it connects, and well-known names such as Obsidian or DaVinci Resolve are misheard less. When Orson isn't sure, it asks instead of guessing. It answers a little later, because it waits for you to finish
- **A quieter pill.** The conversation shows only after a click on the chat button, and the call goes on while you read
- **A new voice.** Lower and calmer, like a British butler
- **Google for searches,** instead of DuckDuckGo, in your default browser

The new listening settings and the voice have not been tried in a real call yet, and this version has not been run on an Apple silicon Mac yet.

Everything else is in [CHANGELOG.md](https://github.com/Appositives-code/Onset/blob/main/CHANGELOG.md).

## Install

Open Terminal, paste this and press Return. It checks the download against GitHub's checksum, and macOS shows no warning this way:

```bash
curl -fsSL https://raw.githubusercontent.com/Appositives-code/Onset/main/install.sh | bash
```

Prefer a download? `Onset-Apple-silicon.dmg` is for Macs with an M chip, `Onset-Intel.dmg` for Macs with an Intel processor, and `Onset.dmg` runs on both.

**Using 2.0 or later?** Onset offers this update in Settings and keeps your settings. Coming from 3.0.1 or later, macOS should keep your permissions. Coming from 3.0.2 or older, it may ask for your keychain password one last time.

**Windows**: the Windows app has not changed since 2.0, so there is nothing to update. New here? Get it from the [2.0 release](https://github.com/Appositives-code/Onset/releases/tag/v2.0).
