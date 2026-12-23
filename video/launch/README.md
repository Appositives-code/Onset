# Onset launch film

42 seconds, 1920×1080, 60 frames a second. Everything on screen, the music and the sounds are made by the files here.

1. `node shoot.js sheet look 7 15.7 36.4` draws still frames at those seconds and updates `events.json`.
2. `node shoot.js film 60 4 2` renders `video.mp4` (four browsers, two samples a frame for motion blur).
3. `python3 mix.py` writes `mix.wav` (music and effects) and `fx.wav` (effects only).
4. Raise `mix.wav` by 2.8 dB through a limiter to about -14 LUFS, add a little grain so the blues don't band, and join the two with ffmpeg.
5. `node thumb.js` draws the thumbnail.

Needs Playwright, ffmpeg, ImageMagick, and Python with numpy, scipy and soundfile. The typeface is Inter (SIL Open Font License).
