# Onset

- The app was called Onset. Keep the bundle identifier `app.cove.Cove` and attach both `Onset.dmg` and `Onset.dmg` to releases, so older copies can still update.
- `bash build.sh` builds the Mac app, `ROUNDS=5 TOOLS=1 bash check.sh build/Onset.app shots` tests it. The Windows app is in `windows/`.
