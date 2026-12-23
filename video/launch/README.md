# Onset launch film

42 seconds, 1920×1080, 60 frames a second. Everything on screen, the music and the sounds are made by the files here.

1. `node shoot.js sheet look 7 15.7 36.4` draws still frames at those seconds and updates `events.json`.
2. `node shoot.js film 60 4 2` renders `video.mp4` (four browsers, two samples a frame for motion blur).
3. `python3 mix.py` writes `mix.wav` (music and effects) and `fx.wav` (effects only).
4. Raise `mix.wav` by 2.8 dB through a limiter to about -14 LUFS, add a little grain so the blues don't band, and join the two with ffmpeg.
5. `node thumb.js` draws the thumbnail.

Needs Playwright, ffmpeg, ImageMagick, and Python with numpy, scipy and soundfile. The typeface is Inter (SIL Open Font License).

## Narration

`voice/say.py` holds the script with its timings and speaks it with Kokoro (open model, Apache 2.0): put `kokoro-v1.0.onnx` as `k.onnx` and `voices-v1.0.bin` as `voices.bin` in `voice/`, from the kokoro-onnx releases, plus sherpa-onnx's `whisper-base.en` folder for checking. Then, in `voice/`:

- `python say.py .95 am_michael` speaks every line, and reports late or misheard ones
- `bash go.sh am_michael onset-launch-voice` mixes it over the music and joins it to the film (`g.mp4`, the grained encode from step 4)

The other versions: `say.py .92` with `bm_daniel` (British), `af_heart` (American, female) or `bf_emma` (British, female). Emma's last line is clearer without its second comma, at speed .9.
