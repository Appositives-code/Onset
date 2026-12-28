Onset 3.2.3 fixes a crash in calls with Orson, the assistant, and the reason it heard you badly. For the Mac app; the Windows app has not changed.

## What's new

- **No more crash.** Onset could quit at the start of a call
- **Hears you properly.** The part of macOS that takes out echo and noise never started on our test Mac. Now it does, and you can talk over Orson
- **Works faster.** In a call it sees the window it works in live, and it can do several small steps in one go. It still asks before anything sensitive
- **Escape twice stops a job,** and the call goes on

The microphone was tested on an Intel Mac. A whole call with Google has not been tried with this version yet, and neither has an Apple silicon Mac.

Everything else is in [CHANGELOG.md](https://github.com/Appositives-code/Onset/blob/main/CHANGELOG.md).

## Install

Open Terminal, paste this and press Return. It checks the download against GitHub's checksum, and macOS shows no warning this way:

```bash
curl -fsSL https://raw.githubusercontent.com/Appositives-code/Onset/main/install.sh | bash
```

Prefer a download? `Onset-Apple-silicon.dmg` is for Macs with an M chip, `Onset-Intel.dmg` for Macs with an Intel processor, and `Onset.dmg` runs on both.

**Using 2.0 or later?** Onset offers this update in Settings and keeps your settings. Coming from 3.0.1 or later, macOS should keep your permissions. Coming from 3.0.2 or older, it may ask for your keychain password one last time.

**Windows**: the Windows app has not changed since 2.0, so there is nothing to update. New here? Get it from the [2.0 release](https://github.com/Appositives-code/Onset/releases/tag/v2.0).
