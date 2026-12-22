---
name: motion-video
description: How to plan, build, score, check and package a motion graphics video in code (launch films, promos, explainers, showreels, shorts), with its thumbnail and title. Always read this first when asked for any video, animation, motion graphic, trailer, thumbnail or video title for Onset or anything else.
---

# Motion video

Lessons collected from the projects listed at the end, in our own words. The owner asked for these to be used in every future video.

## 1. Order of work
1. **Brief.** One product, one promise, one viewer. Default 30 to 45 s, 1920x1080, 60 fps, -14 LUFS.
2. **Reference.** Name one or two films that set the bar. Learn pacing, camera and score shape. Never copy shots, characters, logos, melodies or fonts.
3. **Three structures,** then choose one. The first idea is usually the cliché.
4. **Shot list.** For each shot: what the viewer must understand (one "read" at a time), framing, camera move, length and why.
5. **Beat grid before pictures.** Every cut on a downbeat, every hit on a beat. One timeline file drives picture, music and effects.
6. **Three style frames** with the real drawing code. Fix the look before animating.
7. Build, look, fix. Then sound, then the final checks, then thumbnail and title.

## 2. Story
- Hook in the first 3 seconds, before any logo. Someone or something wants something, one thing changes, and it ends differently.
- Problem, turn, proof, payoff. The ending echoes the opening image.
- One signature shot people remember, at the emotional peak.
- One idea per shot. If a beat needs explaining, cut it.

## 3. Rhythm
- Alternate fast and slow. A film at one speed has failed. Include one real pause (0.3 to 0.75 s) right before the biggest moment.
- Fast actions, slow meanings: the move can be quick, what it means must hold. First drafts are nearly always too fast.
- Text stays for about letters / 15 + 1.5 s after it lands. Brand name holds at least 1 s, better 2.
- Whole-screen hits (zoom punches, flashes) at most 3 times. On other beats only the subject moves. No camera shake.

## 4. Motion
- **Seams.** How a shot leaves decides how the next enters: same axis, same direction, same speed, cut in mid-move. Zooming in stays zooming in. Choose one main direction for the film and keep others for moments that mean something.
- Carry an object across the cut (a pill, a cursor, a card). It beats any fade.
- Causes: click, squash, release, flight, landing, reaction. An effect starts on the exact frame of its cause.
- Ease everything. Entrances 0.8 s at most, exits about 75% of that, staggers 0.5 s in total. Soft overshoot is fine, bounce and elastic are not.
- Nothing wobbles just to stay alive. Between entrance and exit, reveal something, move the camera with a purpose, or let the interface do its job.
- Anticipation, overlap, arcs, weight. Parts settle at different times; never move twins in unison.
- Use at least four different camera moves. A group speeds up as it arrives and then rests for half a second.

## 5. Look
- Everything comes from the product: its colors, type, corner radii and materials. One accent color. Real interface at real density, never filler cards.
- Lots of empty space, one clean sans with tight tracking, no full stops in on-screen text.
- At 1080 px on the short side: headlines 56 px or more, anything meant to be read 32 px or more, key lines 4 px or more. Check at 480 px wide, the size of a phone.
- Avoid: shockwave rings, particle bursts, RGB split, lens flares, neon grids, shine on every card, gray drop shadows on everything.
- 3D: soft area light plus a dim environment, slow orbit, slight depth of field. Draw textures at 2 to 4 times their size. Bloom only on what really glows, light vignette, almost no noise.
- Pixel art: few colors, hard steps, clear silhouette, fast in and slow out, one white frame at impact.
- Physics (blocks, dominoes, piles): simulate with fixed steps and a fixed seed, record positions, then play them back so every frame can be repeated.
- Diagrams: one point each, few boxes, one accent, labels that never touch lines.

## 6. Building
- The picture is a pure function of time: `render(t)`. No timers, no `Date.now()`, no unseeded random, no state between frames. Then frames can be drawn in parallel and in any order.
- HTML, SVG and canvas for interface films; three.js for 3D; Manim style for maths. Capture with Playwright, join with ffmpeg.
- Paint the page background the film's color, or cuts flash white.
- Don't put opacity or filter on an element that keeps 3D children. Fade its wrapper.
- For real motion blur, draw 2 or 3 moments per frame and average them.

## 7. Sound is half the film
- Original score, or music whose license allows commercial use. Keep a credits file.
- Three layers: room, effects tied to actions, music. Every visible action has a sound that fits its material. Real clicks and air, not game bleeps.
- Two near-silences. The first sound after a silence is one of the most important in the film.
- Put the *peak* of an effect on the event, not the start of its file. Bring sound over a cut early or late at least twice.
- With given music, find the beats with librosa: fit a straight line through all beat times instead of trusting the reported tempo, and check half and double time against the kick drum. Error 15 ms or less.
- Keep 20 to 120 Hz under control. Add upper harmonics to bass so phones play it. Master to -14 LUFS with a true peak under -1 dB. Deliver a version without music too.

## 8. Checks before delivery
- A contact sheet every second, and strips every 0.1 to 0.2 s around each cut and key move.
- Is it readable at phone size? Does every text hold long enough? Any blank frame, clipped word, overlap or empty shot?
- `ebur128` for loudness, `blackdetect` for blank frames, onsets of the final file against the cue list (3 frames or less).
- One full viewing with fresh eyes, then one round of fixes for everything found.
- Claims must be true and shown honestly. Never invent ratings, users, prices or screenshots.

## 9. Thumbnail and title
- Thumbnail 1280x720: one subject, 4 words or fewer, huge type, strong contrast, readable at 160 px wide. Keep the lower right corner free (video length sits there).
- It opens a question that the title answers in part and the video answers fully. Title and thumbnail never repeat each other.
- Title under 60 characters, the interesting part in the first 40. Make three to five and pick with a reason. No false promises: they cost watch time.
- First line of the description says what it is and links to it. Add chapters if longer than a minute.

## Where the lessons come from
Read the original again when a video needs its specialty. Nothing here is copied code.

| Project | Use it for |
| --- | --- |
| lemomo-ai/lemo-opuscar | Directing method, 99 film styles, sound and beat map (check its license) |
| heygen-com/hyperframes | HTML to video, matching speed and direction across cuts |
| Vincentwei1021/video-shotcraft | Product film shots, taste rules, beat sync, final review |
| patch-gg/pixelfx | Pixel art effects (MIT) |
| JohnHeibel/ClaudeAnimationBase | Hand-painted cartoons, acting and timing (MIT) |
| ManimCommunity/manim | Maths and diagrams that build themselves |
| librosa/librosa | Finding beats and hits in music |
| ahujasid/mcp-for-blender | 3D scenes in Blender, needs Blender on a computer (GPL) |
| mrdoob/three.js, pmndrs/react-three-rapier, pmndrs/react-postprocessing | 3D, physics, bloom and depth of field in the browser |
| yihui-dev/awesome-opus5-5-videos, joeseesun/opus-video-prompts | Examples and prompts to learn from |
| cathrynlavery/diagram-design | Clear editorial diagrams (MIT) |
| anthropics/skills, obra/superpowers, affaan-m/ECC | Writing skills, planning and reviewing work |
| mvanhorn/last30days-skill | Finding what people talk about before choosing a topic |
| cloudflare/security-audit-skill, NVIDIA/SkillSpector | Checking code, and checking a skill before installing it |
| stablyai/orca | Running several coding agents side by side |
