# Onset

- For any video, animation, thumbnail or video title, read `.claude/skills/motion-video/SKILL.md` first and follow it. The owner asked for this every time.
- The app was called Onset. Keep the bundle identifier `app.cove.Cove` and attach both `Onset.dmg` and `Onset.dmg` to releases, so older copies can still update.
- `bash build.sh` builds the Mac app, `ROUNDS=5 TOOLS=1 bash check.sh build/Onset.app shots` tests it. The Windows app is in `windows/`.
