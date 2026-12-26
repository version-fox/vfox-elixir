# Elixir and Erlang/OTP walkthrough

[简体中文](https://version-fox.github.io/vfox-elixir/#tour) · [English](https://version-fox.github.io/vfox-elixir/en/#tour)

The 40-second silent walkthrough pairs Elixir 1.16.2 with OTP 26.2.3 in a fresh macOS project running Bash and vfox 1.1.1. Compare that with Elixir 1.20.5 and OTP 28.5.0.11 in the version picker. The last line of `elixir --version` identifies the OTP major version used to compile Elixir. The pair buttons show tested examples. Consult the [official compatibility table](https://hexdocs.pm/elixir/compatibility-and-deprecations.html#between-elixir-and-erlang-otp) for other combinations.

## Preview both routes

Run from the repository root with Python 3.10 or newer. The builder and its tests use the standard library. The optional preview server supports byte ranges for video seeking.

```sh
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

Only media regeneration needs Node.js 22+, FFmpeg with libx264 and libvpx-vp9, and the local canvas dependency. Run from the repository root.

```sh
npm install --prefix .tour-tools --no-save --no-package-lock @napi-rs/canvas@0.1.80
NODE_PATH="$PWD/.tour-tools/node_modules" node website/render-tour.js
python3 -m unittest discover -s website
python3 website/build.py
```

Commit the updated `tour.mp4`, `tour.webm`, `tour.webp` and `prism.webp` from `website/assets/` with the source change. H.264 and VP9 share the same 1280 × 720 frames at 24 fps.

## Before publishing

1. Test both routes at phone and desktop widths. Switch OTP pairs and managers with the keyboard, then copy the command and check its version.
2. Play all six chapters, choose the other caption track and open a copied chapter link. Check that switching languages restores the choices and pauses on the same frame.
3. Block `site.js` and verify that native controls, both examples, the command transcript and the download remain usable. Block both video sources with scripts enabled and check that the transcript opens.

Pages tests and builds pull requests, deploys main and refreshes from trusted main after a successful plugin publication, including tag releases.
