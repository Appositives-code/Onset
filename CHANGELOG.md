# Changelog

## 2.2.1

- The CPU and graphics temperatures now come from the same sensors as Apple's `powermetrics`, so the numbers match. The CPU used to come from a sensor that jumps around from one moment to the next.
- A sleeping Radeon shows 35°, as it does in `powermetrics`.

## 2.2

- Keep the CPU between two temperatures you choose, such as 80° and 85°. The fans speed up as it warms through the range, and macOS takes them back if it stays above it. Find it on the Performance page under Fans.
- The graphics temperature now comes from the graphics chip itself. It used to come from a sensor beside the chip, which read about 10° too low.
- The launcher opens when you press Control and Command together and let go. A shortcut you chose yourself stays as it is.
- Any Onset shortcut can now be two or more modifier keys with no other key.

## 2.1

- The launcher is now a wheel around the pointer with only the apps you choose. Point at one and click, or use the arrow keys, a number or the first letter of its name. Clicking the middle closes it.
- Choose up to 30 apps and drag them into order on the Launcher page. Until you do, the wheel shows the first apps in your Dock.
- The full screen and compact grids are still there under Style.

## 2.0.1

- Fixed the conversion wheel flickering and jumping while you moved files around it. It now stays where it opened until you drop the files, let go of the key or move well away.
- Fixed Quit on close quitting apps you had not closed. An app now quits only when you click the red button on its last window.
- Fixed the Performance page not following Low Power Mode when you change it in System Settings.
- Fixed the launcher's hot corner not closing it, arrow keys moving behind an open folder, and the launcher staying open after a drag that ended outside it.
- Fixed the command bar using the launcher's shortcut. It now starts with Control, Option and B. Also fixed trading keys between two shortcuts.
- Fixed Undo, Redo and Select All in Onset's text fields, and typing commas in lists.
- Fixed Organize Pages leaving out everything after page 500, and running conversions dropping off the list.
- Fixed page ranges with a typing mistake being read as page 1, and very long file names with accents failing to save.
- Fixed timers finishing late after the Mac sleeps, and an old keep-awake timer ending a newer one.
- Fixed the app switcher showing every app after you minimize or hide a window of one app, and its arrow keys on smaller screens.
- Fixed screen recordings being lost if Onset quits while recording, and the recording clock counting paused time.
- Fixed hidden apps in the volume mixer having no way back, and device priority missing a new microphone.
- Fixed upcoming events going stale when the calendar was empty, and long events marking only their first day.
- Fixed lyrics not being looked up again after a connection problem.
- Fixed Onset using more power than needed after its window had been minimized, and pinned pictures staying in memory once closed.

## 2.0

- Added a new name and icon. Settings from 1.1 carry over.
- Added a file converter with drag rings for formats, tools and file actions.
- Added an app launcher with search, pages, folders and layout backups.
- Added appearance settings for the notch, menu bar, Dock, window and Lock Screen.
- Added small spinning 3D AirPods and headphones in the notch when you connect them, with the battery beside them.
- Added the battery of your connected Bluetooth device to the closed notch, beside the music too, and every device to the Power tab. Onset warns you at 20% and 10%.
- Added Moonlight and Clear glass looks with their own light and edges.
- Added a calendar tab, meeting links, shuffle, repeat and a sound output picker.
- Added volume styles, waveform styles, and music beside a timer or conversion.
- Added a Features page with more than 60 optional tools. Each is off until you turn it on.
  - Windows and Dock: layouts, edge snapping, move and resize anywhere, an app switcher and Dock previews.
  - Mouse and keyboard: smooth or reversed scrolling, mouse button shortcuts, a Super key, text snippets and a quit guard.
  - Clipboard and files: a searchable clipboard window, plain paste, link cleaning, cut in Finder and disk image installs.
  - Sound: a volume mixer for each app, output switching, device priority and microphone mute.
  - Energy and displays: keep awake rules, brightness for every monitor and extra brightness on XDR displays.
  - Everyday tools: a command bar, radial menu, scratchpad, screenshots with markup, screen recording, and text and colors from the screen.
  - Monitoring: menu bar readings, alerts, lyrics, downloads and AI agents in the notch, and a companion.
- Added a Utilities page for app updates, Homebrew, processes, ports and wallpaper.
- Made Onset lighter: its window and launcher give their memory back after you close them, and copied pictures share a limit of 40 MB, oldest first. Pinned ones stay.
- Added focus rounds to the timer, a connection speed test, and export and import of settings.

## 1.1

- First public release.
