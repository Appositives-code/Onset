# Changelog

## 3.2.3

**Orson hears you properly**
- Fixed: the part of macOS that takes out echo and background noise never started on the Mac this was tested on, so Orson heard the raw room, and nothing at all while it was talking. It now starts, and you can talk over Orson.
- Orson answers a little sooner after you stop talking.
- The pill says Connecting until the microphone really hears you.
- When headphones connect or macOS stops the sound in the middle of a call, the call goes on.

**No more crash**
- Fixed: Onset could quit at the start of a call, when macOS stopped the sound in the same moment.

**Orson works faster**
- During a job in a call, Orson sees the window it works in live, at most one picture a second and only when something changed. It needs Screen Recording access, and it never sees password apps.
- It can do up to eight small steps in one go, and waits less between steps. It still stops to ask before anything sensitive.
- Press Escape twice to stop a job. The call goes on.

## 3.2.2

**Orson listens better**
- A short pause no longer ends your sentence. Orson waits almost a second instead of half of one, so it answers a little later.
- The start of your first word is kept, and so is what you say while it is still connecting.
- Google gets the languages your Mac is set to and a fixed list of well-known names, such as Obsidian and DaVinci Resolve, so those are misheard less.
- When Orson isn't sure what you said, it asks instead of guessing.

**A quieter pill**
- The conversation stays out of sight until you click the chat button. Another click hides it, and the call goes on.
- Without it you see only what Orson is doing, a question that needs your yes, and anything that went wrong. If you type, you still see the newest answer.

**Also**
- A new voice for Orson: lower and calmer, like a British butler.
- Web searches from Orson and the command bar go to Google instead of DuckDuckGo, in your default browser.

## 3.2.1

**Orson asks less**
- Orson gets on with what you ask, without a question before every job.
- It asks first only for sensitive things: before it sends, posts, buys, deletes, accepts or installs anything, changes a system setting, or runs a command in Terminal.
- Making and moving files, calendar events, closing apps, new lines in notes and moving around in System Settings no longer need a yes.
- After it has read a page or a message, it still asks before opening an unusual web address, because the address could carry something away. Say "stop" at any time and it stops.

**Macs with an M chip**
- A second way to read temperatures, from macOS's own list of sensors, for chips whose sensors have new names. Not tried on a real M chip yet.

## 3.2.0

**Meet Orson**
- The assistant has a name. Ask Orson for a whole job, such as "open YouTube, scroll a little and play any video", and it carries it through after one yes.
- It sees web pages in Chrome and browsers like it. Before, it saw only the toolbar.
- It works in other apps too, such as Finder, Notes, Spotify and Obsidian, and opens a window by itself when an app has none.
- It can look at apps that don't describe themselves, click and drag in them, right click, scroll sideways and wait for a page or a download. Only that app's window is in the picture.
- Ask it to install an app, such as VLC: Orson gets it from its maker, macOS checks it, and it goes into Applications. Apps Apple hasn't checked are refused, and only you type your password.
- A noise in the middle of a job no longer ends it. "Stop" does.
- It still asks again before it sends, buys, deletes or accepts anything, and before it installs a download.

## 3.1.0

**Words behind your wallpaper**
- The day and the time now stand on your wallpaper by themselves, with whoever is in the picture in front of them. It works on pictures and live wallpapers, and again on every new one you set.
- Onset looks for the place and the size where the words are partly hidden and can still be read. On a bright wallpaper they turn dark. When nothing stands out in a picture, they are plain words.
- Ten text styles to pick from, with a new round lettering, Onset Ring.
- The same on the Lock Screen, with a style of its own if you like.
- It is all on the Wallpapers page, and one switch turns it off. Fonts, colors, sizes and your own words are behind Customize.

**An assistant that does things**
- It is a small pill of clear glass at the bottom of the screen.
- It can work in your apps: read the window, click, type, press keys, use menus, scroll, and make, move or trash files. Before each task it says exactly what it is about to do and waits for your yes.
- It never touches password fields. It needs Accessibility access.
- "Open Gmail" opens Gmail. "Write an email" writes one, with the address, the subject and the text filled in, and leaves sending to you.

**Your wallpaper everywhere**
- Onset's window always shows your own wallpaper, and changes with it.
- The Dock and the menu bar can take the color that fits the wallpaper by themselves: Match my wallpaper, on the Appearance page.

**The notch**
- It no longer disappears when you change desktops or a window covers the screen, and it is on every desktop, full screen included.
- Music is the first tab.
- Notifications only in the notch: the Mac's own banners stay away in full screen too, and while the notch is open. Alerts that wait for an answer can join them, with a switch in Settings.

**Lock Screen**
- The view with the cover on the left and the lyrics on the right now has the cover, large and blurred, as its background.

## 3.0.9

**Much lighter on your Mac**
- Onset's window over a live wallpaper kept the graphics chip at 70 to 80%. It now takes about 2%, and looks the same. The cause was the window's shadow, which macOS worked out again for every picture of the wallpaper.
- The Lock Screen with a live wallpaper, the player and its words went from about 65% to about 11%.
- Both were measured on a 16-inch MacBook Pro with an Intel chip.

**Text on your wallpaper**
- The day, the date, the time or your own words on the desktop, and the same letters on the Lock Screen if you like. It is off until you turn it on, on the Wallpapers page.
- Every font on your Mac, and wide cut letters made for Onset. Solid, clear glass, frosted glass, outline or fade, with size, weight, spacing, tilt, color, shadow and place to set.
- Whoever stands out in the picture stands in front of the words. The words are drawn once a minute, and add nothing you could measure on the graphics chip.

**A shorter notch**
- The tabs for music and the shelf moved up beside the title, and the button that opened Onset is gone. Right-click the notch to open Onset or quit it.
- It closes the moment the pointer leaves it.
- The notch and the Lock Screen no longer jump in size as they appear.

## 3.0.8

**Music is back in the notch**
- Open the notch and the player is there, for songs and videos from any app: the cover, a bar to move through it, the track controls and the sound output.
- The shelf has its own tab beside it. Click a tab or swipe across with two fingers. Files you drag to the notch open the shelf by themselves.
- While something plays, the resting notch shows the cover on the left and moving bars on the right. With nothing playing it is plain black.
- One switch in Settings takes the music away and leaves the shelf and the button that opens Onset.

**Clearer glass**
- The open notch melts from black into bare glass, and you see whatever lies under it: a window, a page or the wallpaper. It no longer takes a color from the wallpaper.

**Notifications in the notch**
- A message or another notification comes out of the notch, and the Mac's own banner stays away. Click it to open it, swipe it up to send it off, or rest the pointer on it to keep it there.
- Notifications with buttons to answer, apps you muted in Onset, and anything that arrives while the notch can't be seen, such as in full screen, still appear at the top right as always. Notification Center keeps all of them.
- This needs Accessibility access. Hiding the Mac's banners has its own switch in Settings.

**Headphones**
- AirPods and other headphones turn in 3D again when they connect, in the notch, with the battery of each part beside them. The turn is drawn beforehand, so your Mac works nothing out in 3D.

**The assistant only speaks**
- With Gemini, opening the assistant starts a conversation at once. Sound goes to Google while you talk and the answer comes back as it is spoken, so there is no pause for a recording to be sent. You can talk over it.
- A connection that drops is made again and goes on with the same conversation. When something is wrong, it says what.
- Steps that need your yes take it by voice or with a button. Only what you say after the question counts.
- While you talk, everything the microphone hears goes to Google, silence included, until you hang up or mute it. Two quiet minutes end the call.
- Ollama can't listen or speak, so there you still type.

**Depth on the Lock Screen**
- Whoever or whatever stands out in your live wallpaper now stands in front of the time, as on a phone. A head right behind a number covers only its lower part, so you can always read it, and a wallpaper that would hide the time keeps the clock in front.
- Your Mac finds the outline once, by itself, when you choose the wallpaper. After that nothing more is drawn while the film plays. Turn it off with Depth in Settings, under Lock Screen.

**Lyrics in time**
- Each line now comes at its own moment instead of at the next look, which could be up to 0.4 seconds late.
- Where the words have a time for each word, the light runs through them exactly then. Where only the line has a time, the whole line lights up. It used to guess.
- macOS moves the lines, so they glide even when your Mac is busy. The cover, the words and the player stay in place between two songs, and pausing no longer makes the lyrics jump.

**The Lock Screen's clock**
- A new clock in tall, narrow numbers that let some of the wallpaper through toward the bottom, and new thin, round and serif ones to choose from. It shows where Onset draws the Lock Screen: over your live wallpaper and with an album photo.

**Lighter on your Mac**
- Snow and rain move in small groups. There are 35 moving pieces where there were 261, and changing the amount or the wind no longer builds the whole sky again.
- Temperatures, busy apps and other readings are only taken in full while you look at a page that shows them.
- Keep Awake also keeps the Mac working while it is locked. The lid has to stay open.

## 3.0.7

**The notch is glass again**
- The open notch runs from black at the top into the color of your wallpaper, and the bottom is nearly clear, so you see through it. The black laid over it before hid nearly all of it.
- Onset reads the color from the wallpaper's picture on this Mac. For a picture in a folder macOS asks about, the glass keeps a neutral color.
- A depth chosen for the old glass goes back to the middle.
- The handwritten hello in the setup has its rainbow back.

**A simpler notch**
- The notch holds the shelf and one button that opens Onset. At rest it is plain black and shows nothing.
- Everything else it used to hold is on a new Today page in Onset's window: what's playing, timer, notifications, volume mixer, calendar, weather, clipboard and quick tools.
- Music, volume, brightness and other readings no longer appear in the notch. The alerts that matter, such as a low battery, heat or a finished timer, show near the bottom of the screen.

**Out of the way in games**
- While a game is in front, Onset doesn't follow the pointer and draws nothing over the game. The notch rests too, and so do rain and snow set to fall in front of windows. Everything returns when you leave the game.
- The moving wallpaper isn't paused for a game. It stops only when none of it can be seen, as with any other app.
- It recognizes Minecraft and its launchers, Steam games, Roblox, apps macOS files under games, and anything that takes over the whole screen.

**Lighter on your Mac**
- The moving wallpaper and the weather stay still behind the Dock and the menu bar. macOS blurs what lies behind those, and had to do it again sixty times a second. That cost more than playing the video.
- Both run at 30 pictures a second instead of 60, so the graphics chip has far less to do. Each picture of a 60 film blends two of its moments, as a film camera does, so movement stays smooth. A wallpaper you already use is made again once, at 30.
- They rest only while windows hide all of the moving part, and carry on as soon as any of it shows. After 20 seconds of rest the video leaves the memory, and comes back where it stopped.
- The volume mixer asks macOS about your open apps only when one opens or quits.

**Only the essentials**
- Onset went from 75 optional tools to 18: window layouts, clipboard, volume mixer, microphone mute, keep awake, displays, assistant, command bar, colors, text from the screen, screenshots, recording, app updates, menu bar readings, lyrics, downloads, weather and moving covers.
- Every mouse and keyboard tool is gone, with everything that listened for keys, clicks and scrolling to change them. The volume and brightness keys are macOS's again.
- Scrolling, pointer speed, Caps Lock and separate spaces go back to macOS's own settings if Onset had changed them.
- The launcher opens with Command, Shift and Space. A shortcut made only of keys such as Control and Command is replaced, because games use those keys. Opening it from a screen corner is gone.
- AI agent usage is gone. It read the agents' logs without a pause and could keep a processor core busy.
- Also gone: edge snapping, Dock clicks, the radial menu, scratchpad, snippets, new files in Finder, cleaning mode, the camera check, links that expire, AirPlay for one app, headphone modes, device priority, Homebrew, ports, alerts, the companion and extra XDR brightness.
- If you had notes or snippets, the first start saves them as "Notes and snippets.txt" in Onset's Backups folder.

**Face Unlock is gone**
- The first start deletes the face, the Mac password and the storage key Onset kept in the keychain. Touch ID and your password open your Mac as always.

**An assistant that costs your Mac nothing**
- It works with Gemini and Ollama, each with your own key. Both do the thinking on their own computers. Onset sends your question and does what comes back, so there is nothing to download, and it does nothing until you ask.
- Claude, ChatGPT and models running on this Mac are gone. The first start deletes the Claude and ChatGPT keys Onset kept in the keychain.
- Gemini has a free tier with limits. Ollama's online models are paid for as you use them, and need a key from your Ollama account.

**Call your assistant**
- With Gemini, press the phone button and talk. It listens, does what you ask, answers aloud and listens again until you hang up. You can say yes or no when it asks before a step.
- Click the light or press Space to interrupt it. The microphone closes while it thinks and speaks, and the call ends by itself after two quiet minutes.
- Google turns what you say into words and reads the answers aloud, in place of macOS's dictation. The recording goes to Google with your own key. Silence isn't sent, and Onset keeps no recordings.
- If Google's voice can't be reached, or its free limit is used up, macOS reads the answer.

**Three Lock Screens for your music**
- Cover: the album cover with the lyrics under it, on your wallpaper.
- Dark stage: the screen darkens, with a large cover at the left and the lyrics at the right.
- Album photo: the cover fills the screen, with the player and the lyrics on it.

**Also**
- A new icon: the ring behind a mountain in first light.
- The mountain is a choice for Onset's window again. After choosing another background there was no clear way back.
- Choices in a row turn white when chosen, like everything else.

## 3.0.6

**Gemini in the assistant**
- Connect Google's Gemini with your own key, next to Claude, ChatGPT and a free model on this Mac. Onset lists its models and starts with one that Google also offers in its free tier.
- On the free tier Google may use what you send to improve its products. Onset says so before you connect.

**Black and white controls**
- Buttons, switches, sliders, dials and symbols are black, white and gray, in the window, the notch, the launcher and the assistant. What you choose turns white. The mountain behind the window keeps its colors.
- Color is left for what is yours: covers, app icons, photos, wallpapers and the drawing tools.
- The blue and the colored styles Onset came with turn gray. A color you mixed yourself stays.

## 3.0.5

**Face Unlock is back, built again**
- It is based on glance by Jonathan Zhou and a new face model, SFace. It knows you from the front and from the sides, tilted and in poor light.
- Nothing waits on the camera any more. The camera, the looking and the window each run by themselves, so Onset stays smooth while it looks.
- Adding your face works like on a phone: look straight, then move your head in a circle until the ring is full.
- It turns away screens and glare around a face, and waits until you blink or turn your head a little. You can switch the waiting off. A good video of you could still fool it.
- A camera that stops sending pictures, for example after sleep, is opened again by itself.
- Locked apps, filling in macOS's password windows and asking for your face before a step are back too. Add your face again to use them.

**An assistant**
- Press Control, Option and A, type or say what you want, and it happens: write an email, open or quit an app, add an event, find a file, set a timer, control the music, or run any Onset tool.
- Connect Claude or ChatGPT with your own key, or a free model on this Mac with Ollama, then choose the model. Setup asks once, and you can do it later.
- It writes emails but never sends them, and asks before it quits an app or changes your calendar. The key stays in the keychain.

**Settings**
- A new window: a mountain at dusk with the time behind its peak, tabs of clear glass along the top, and large tiles for everything you switch on or off.

**Live wallpapers**
- A new Wallpapers tab with 24 moving wallpapers of real footage. Choose one and it downloads, loops without a jump and plays behind your icons. Only the one in use is kept.
- Rest the pointer on a wallpaper and it plays right there. It streams, so looking around saves nothing on your Mac.
- Your own MP4 and MOV videos work too. A file that only pretends to be a video is refused.
- Choose a folder and every video in it shows in the gallery. The videos stay where they are. Only the one in use gets a light copy, made to fit your screen, and it goes away when you choose another.
- It moves on the Lock Screen too. Your password field stays as macOS draws it. You can switch this off.
- Films that already loop stay as they are, and quick ones play at up to 60 pictures a second.
- It has no sound, and it rests in Low Power Mode, behind full screens, while the display sleeps and, if you like, on battery. Turning it off puts your own picture back.

**On the desktop**
- Snow, rain, storm, autumn leaves, blossom, fireflies, bubbles and confetti are back, built again so that they fill the whole screen. They are under Appearance, Desktop.

**The wheels**
- The app wheel and the converter's wheel share the same clear glass.

**AirDrop**
- The light plays only when you send something and when something arrives, no longer while you drag a file.

## 3.0.4

**Face Unlock is gone**
- It was slow, froze while adding a face, and an ordinary camera can't tell a person from a good photo. Touch ID and your password open your Mac as always.
- The first time this version starts, it deletes the face and the Mac password Onset may have kept in the keychain.
- Locked apps, filling in macOS's password windows, and asking for your face before a step went with it. "Install disk images" is still in Settings, under Features.

## 3.0.3

**The notch**
- The buttons work again. In 3.0.2 an invisible layer over the glass style caught every click.
- Convert, Shelf and Activity no longer push the row of buttons out of place.

**Face Unlock**
- Your face opens your Mac. Look at the Lock Screen and Onset types your password for you. Touch ID and typing keep working.
- When macOS asks for your password in a window, click Look at me in the notch and Onset fills it in.
- The scan is much faster, large enough to see on the Lock Screen, and says what to do: come closer, blink, turn.
- It finds you in poor light and from further away, and learns how you look over time. Adding your face takes about ten seconds.
- The curtain is gone.

**Settings**
- Half as many places in the sidebar. Pages that belong together stand next to each other at the top.
- The window is black at the top and melts into glass, like the notch.

**Wallpaper**
- Live wallpaper, weather over the desktop and the wallpaper browser are gone from Onset. An app of their own may come later. Your old picture comes back, and the copy Onset kept of your video goes to the Trash.

**Updates**
- After this one, macOS no longer asks for your keychain password when Onset updates.

## 3.0.2

**The notch**
- Much smoother. It opens and closes at the full speed of the screen and uses less of the processor on the way.
- It opens by itself when the pointer reaches it. You can go back to clicking in Settings.
- The row of pages sits inside the box, along the bottom, in order from most used to least.
- Lyrics fit inside the resting notch and no longer stretch it. Beside a real camera there is no room for words, so there they show once it is open.
- New player and weather layouts.

**Lock Screen**
- The dark patch over your wallpaper is gone. Only the time, the cover, the player and the words are there, with no weather, battery or events.
- The player is real glass, in three kinds: clear with edges that bend your wallpaper, soft, and frosted. The words are larger, and more lines show at once. Choose whether they stand beside the cover or under it.

**AirDrop**
- It takes the whole right side of the screen, with a light at the edge that takes the file in, and a ripple across the screen when you send and when something arrives.
- Sending through a phone's browser has been removed.

**Face Unlock**
- Installs, updates, removals, permissions and imports in Onset can ask for your face instead of a click. It has its own page. macOS's own password windows still need your password or Touch ID.
- The scan comes out of the notch, looks more often, and needs a blink and more matches before it says yes. After several strangers it only takes Touch ID or your password.

**Wallpaper**
- Use your own video as a live wallpaper, on the desktop and the Lock Screen.
- Snow, rain and other weather over the desktop.

**Settings**
- The whole window is one sheet of glass.

## 3.0.1

**Updates**
- Onset is now signed with its own certificate. macOS asks for your permissions one last time after this update, and later updates keep them.
- From this version on, Onset only installs updates signed with that same certificate.
- There is a version made for Apple silicon and one made for Intel. Onset looks at the Mac it is on and gets the right one.

**The notch**
- On a Mac without a notch, a plain black one now sits at the top of the screen, as large as a real one on that display. On a Mac with a notch, Onset is exactly as large as the notch until something happens.
- It opens when you click it. Opening without a click can be switched on in Settings.
- Nothing is shown inside it until something happens. Readings such as the temperature or battery can be switched on in Settings.
- The open notch is smooth frosted glass, black at the top and clearer toward the bottom, with no colored line. It turns darker over a white page, so words stay readable. The clear, bending glass and the line of light are still in Settings.
- The player has a new, calmer layout. Swipe sideways for the other pages, or move the pointer back up to the top edge to see them all.
- The player stays plain. Color from the album cover is a setting now, and it is off.
- Fixed a cause of album covers missing from the Lock Screen on newer versions of macOS.

**AirDrop at the edge**
- Swipe a file to the side of the screen and a drawer comes out with the people nearby. Let go on someone to send it, or let go on the drawer and choose afterwards.
- It replaces the old drop spot, which was slow and only passed files to your phone's browser. If a phone is paired, that is still a button in the drawer.
- The list of people uses parts of AirDrop that Apple hasn't opened to apps, so there is a switch for it. Without it, the drawer opens AirDrop's own window.

**Face curtain**
- A black sheet could stay on the screen after the curtain opened. It no longer does.
- Adding your face works again. It used to wait for a head turn it could not measure.
- The blink is now recognized, and a photo that is tilted, bent or shaken doesn't pass for one.
- It says what would help, such as more light or coming closer, and stops when someone else is in the picture.
- New: Extra careful, which also asks for a turn of your head, and more looks for glasses or other light. If it knew your face before, add it again.

**Apple silicon**
- The power modes work without the parts only Intel Macs have, and offer High Power Mode where the Mac has it.
- Temperatures come from the right sensors, and gestures are timed correctly.

**First launch**
- Onset writes hello by hand, in one flowing line, inside the notch when you set it up. You can see it again in Settings.

## 3.0

**The island**
- One piece of clear glass that stretches, splits and merges. It rests at 99 by 25 points, or at the exact size of a real notch, and turns from black to glass as it opens.
- Two things at once, a thin line of light along the lower edge, and glass, light and dark styles with a size slider.
- The first launch happens inside the island. You choose what to turn on, and Onset asks only for the permissions that needs.
- Words in time from your own files or lrclib.net, what plays next in Apple Music, a sound output picker and an equalizer for each app.
- Weather with the sun's path, hours and UV. Coding assistants: Claude Code, Codex, Gemini and Copilot, and a note when one needs you. How long the Mac stays awake.
- New Lock Screen scenes, clock styles, and covers that can stand in front of the clock.

**Your phone**
- Phones are now paired, and everything they send or receive is encrypted. Scan the new code once.
- Photos as JPEG, copying what arrives, four arrival animations, and a drop spot whose side, height and reach you choose.

**New tools**
- Recordings can zoom in where you clicked, or hold only sound. Screenshots can carry a watermark.
- Your own scripts in the command bar, an emoji grid, and files you can drag out of the results.
- New files in Finder in eight kinds, and from your own templates.
- Groups on the radial menu, descriptions for clipboard items, open UDP ports, and trackpad-style pinching with a mouse.
- The cleaner finds old downloads from chat apps.

**Things macOS doesn't offer**
- Turn off one display while the others stay on. It comes back by itself after 15 seconds unless you keep it off, and a small guard process brings it back if Onset ever stops.
- Links that expire. Files go straight from your Mac to anyone on your Wi-Fi, encrypted, or through storage of your own to anyone at all. Choose ten minutes, an hour, a day or a week, and how many downloads.
- AirPlay for one app. Send Music to a speaker and keep everything else on the Mac. It needs macOS 14.2.
- Album covers that move, in the island and on the Lock Screen. Onset finds who is on the cover and moves them apart from the background. Apple's own moving covers are a switch.
- A face curtain. It covers every display and opens when it sees you blink, or with Touch ID. Your password stays with macOS, and the Mac locks if Onset stops.

**The window**
- New design for every page, a Home page, one search for every page and setting, and a page for permissions.
- Settings has a live island, a reset with undo, and an import and export that now include every switch.

**Fixed**
- The cleaner moves everything to the Trash. It used to delete caches and logs for good.
- The fans go back to macOS before the Mac sleeps.
- A group of settings no longer goes back to its defaults when a new version adds something to it.
- Onset can now be signed with a certificate of its own, so macOS keeps its permissions after an update. This version isn't signed that way yet.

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
