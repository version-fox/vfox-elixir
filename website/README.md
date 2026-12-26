# Elixir and Erlang/OTP walkthrough

[简体中文](https://version-fox.github.io/vfox-elixir/#tour) · [English](https://version-fox.github.io/vfox-elixir/en/#tour)

The 40-second walkthrough pairs Elixir 1.16.2 with OTP 26.2.3 in a fresh macOS project running Bash and vfox 1.1.1. Compare that with Elixir 1.20.5 and OTP 28.5.0.11 in the version picker. The last line of `elixir --version` identifies the OTP major version used to compile Elixir. The pair buttons show tested examples. Consult the [official compatibility table](https://hexdocs.pm/elixir/compatibility-and-deprecations.html#between-elixir-and-erlang-otp) for other combinations.

## Preview both routes

Run these commands from the repository root. Use Python 3.10+, Node.js 24 with npm, ffprobe, FFmpeg with libx264, libvpx-vp9, AAC, libopus and `cues_to_front` support, and DejaVu Sans and DejaVu Sans Mono (Helvetica Neue and Menlo on macOS). On Ubuntu 24.04, install `ffmpeg` and `fonts-dejavu-core`. The local preview server supports byte ranges for seeking.

```sh
npm ci --prefix website --ignore-scripts --no-audit --no-fund
node website/render-tour.js
python3 -m unittest discover -s website
python3 website/build.py
npx --yes http-server@14.1.1 _site -a 127.0.0.1 -p 8080 -c-1
```

After building, run `python3 website/check_copy.py` to check both languages in headless Chrome. Set `CHROME_BIN` to your Chrome executable if `google-chrome` is unavailable. The check controls clipboard responses in a temporary copy of the site. It exercises delayed permissions, manual selection and chapter links without changing the system clipboard.

Open [Chinese](http://127.0.0.1:8080/) and [English](http://127.0.0.1:8080/en/). The build reads the plugin and minimum runtime versions from `metadata.lua`. Use `--base-url` to preview another deployment URL.

## Keep commands, captions and art in sync

- Edit shared recipes in `site.json` and translations in both files under `locales/`. The builder checks for missing and unused messages.
- Each `tour_<id>` message supplies a WebVTT cue and transcript entry. Changing just the text requires a normal build. Terminal output is abridged. Keep results separate from commands so the copy buttons only return shell input.
- For new commands, version changes or timing edits, run the example in a clean project, then update `tour.json`. Each chapter starts at a whole second. The builder checks the timeline digest embedded in both videos.
- The prism and its red OTP satellite tie the two runtimes together. Keep motion on the illustration and leave copy targets still. The original logo is documented in [LOGO-SOURCE.txt](assets/LOGO-SOURCE.txt).

Commit the sources and any npm dependency changes, including the lockfile. Pages renders `tour.mp4`, `tour.webm`, `tour.webp` and `prism.webp` under `website/assets/` before the tests. Git ignores these files. Rerun `node website/render-tour.js` after changing the timeline, music or artwork. Once the media exists, caption-only edits need just the Python build. H.264 and VP9 share the same 1280 × 720 frames at 24 fps.

## Before publishing

1. Test both routes at phone and desktop widths. Switch OTP pairs and managers with the keyboard, then copy the command and check its version.
2. Play all six chapters, choose the other caption track and open a copied chapter link. Check that switching languages restores the choices and pauses on the same frame.
3. At 568 × 320 and 844 × 390, open each language at `#tour`. Tap Play, then jump to 00:17 to select OTP 26.2.3. After each tap, check that the full picture, captions and seek bar fit without scrolling by hand.
4. Block `site.js` and verify that native controls, both examples, the command transcript and the download remain usable. Block both video sources with scripts enabled and check that the transcript opens.

Pages tests and builds pull requests, deploys main and refreshes from trusted main after a successful plugin publication, including tag releases.

## Optional background music

The Elixir demo starts paused and muted. Toggle **Music** or **音乐** to hear the instrumental track. The switch follows the native volume controls. Both downloads include the music. The captions and transcript cover every step with the sound off.

Edit the two-bar theme and chord voicings in `website/music.js`. The renderer fits the score to `tour.json`, cues the chapter changes and fades out before the last frame. Run `node website/render-tour.js` again after an edit. The local build needs no music service or audio download. Keep generated media out of Git.

Before publishing, check that the music stays on across a chapter jump and that muting the player updates the switch. The tests check for stereo AAC in MP4, stereo Opus in WebM and audible music in every chapter.
