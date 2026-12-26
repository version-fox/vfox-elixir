# Copyright 2026 vfox-elixir contributors
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#   http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

"""Exercise the published routes and the shared video timeline without a browser."""

import html
import json
import re
import tempfile
import unittest
from html.parser import HTMLParser
from pathlib import Path
from unittest.mock import patch

import build


class MediaTags(HTMLParser):
    def __init__(self):
        super().__init__()
        self.sources = []
        self.tracks = {}
        self.starts = []
        self.downloads = []

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == "video":
            self.video = attrs
        elif tag == "source":
            self.sources.append(attrs)
        elif tag == "track":
            self.tracks[attrs["srclang"]] = attrs
        elif tag == "a" and "download" in attrs:
            self.downloads.append(attrs["href"])
        elif tag == "time":
            self.starts.append(int(attrs["data-seconds"]))


class TourTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(dir=build.ROOT.parent)
        self.addCleanup(folder.cleanup)
        self.site = Path(folder.name)

    def test_score_change_invalidates_the_rendered_video(self):
        source = build.ROOT
        for name in ("site.json", "tour.json"):
            (self.site / name).write_bytes((source / name).read_bytes())
        (self.site / "music.js").write_text("// revised score", encoding="utf-8")
        (self.site / "assets").mkdir()
        for name in ("tour.mp4", "tour.webm"):
            (self.site / "assets" / name).write_bytes(
                (source / "assets" / name).read_bytes()
            )
        with (
            patch.object(build, "ROOT", self.site),
            self.assertRaisesRegex(ValueError, r"tour\.mp4"),
        ):
            build.build(self.site / "_site")

    def test_clean_checkout_explains_how_to_generate_missing_media(self):
        source = build.ROOT
        for name in ("site.json", "tour.json", "music.js"):
            (self.site / name).write_bytes((source / name).read_bytes())
        assets = self.site / "assets"
        assets.mkdir()
        with patch.object(build, "ROOT", self.site):
            for name in ("tour.mp4", "tour.webm", "tour.webp", "prism.webp"):
                with self.subTest(name=name):
                    with self.assertRaisesRegex(
                        ValueError, f"Missing {name}.*npm ci.*render-tour"
                    ):
                        build.build(self.site / "_site")
                    (assets / name).write_bytes((source / "assets" / name).read_bytes())

    def test_each_route_has_working_media_and_matching_local_cues(self):
        build.build(self.site, "https://example.org/plugins/elixir/")
        timeline = json.loads((build.ROOT / "tour.json").read_text(encoding="utf-8"))
        steps = timeline["steps"]
        for route, locale, lang in [("", "zh", "zh-CN"), ("en", "en", "en")]:
            with self.subTest(locale=locale):
                directory = self.site / route
                page = (directory / "index.html").read_text(encoding="utf-8")
                media = MediaTags()
                media.feed(page)
                self.assertCountEqual(
                    [(directory / path).resolve() for path in media.downloads],
                    [
                        self.site / "assets" / name
                        for name in (
                            "tour.mp4",
                            "tour.webm",
                            "tour-zh.vtt",
                            "tour-en.vtt",
                        )
                    ],
                )
                self.assertEqual(media.video["preload"], "none")
                self.assertIn("controls", media.video)
                self.assertIn("muted", media.video)
                self.assertNotIn("autoplay", media.video)
                self.assertTrue((directory / media.video["poster"]).is_file())
                self.assertNotIn(
                    "src", media.video, "A video src would disable codec fallback"
                )
                self.assertEqual(
                    [source["type"] for source in media.sources],
                    [
                        'video/mp4; codecs="avc1.64001f, mp4a.40.2"',
                        'video/webm; codecs="vp9, opus"',
                    ],
                )
                for source, name in zip(
                    media.sources, ("tour.mp4", "tour.webm"), strict=True
                ):
                    self.assertEqual(
                        (directory / source["src"]).resolve(),
                        self.site / "assets" / name,
                    )
                    self.assertTrue((directory / source["src"]).is_file())
                self.assertEqual(set(media.tracks), {"zh-CN", "en"})
                self.assertEqual(
                    [key for key, attrs in media.tracks.items() if "default" in attrs],
                    [lang],
                )
                for attrs in media.tracks.values():
                    self.assertTrue((directory / attrs["src"]).is_file())
                track = (directory / media.tracks[lang]["src"]).read_text(
                    encoding="utf-8"
                )
                self.assertTrue(track.startswith("WEBVTT\n\n"))
                messages = json.loads(
                    (build.ROOT / "locales" / f"{locale}.json").read_text(
                        encoding="utf-8"
                    )
                )
                self.assertEqual(media.starts, [step["at"] for step in steps])
                cues = re.findall(
                    r"^00:(\d\d):(\d\d)\.000 --> 00:(\d\d):(\d\d)\.000\n(.+)$",
                    track,
                    re.M,
                )
                self.assertEqual(len(cues), len(steps))
                ends = media.starts[1:] + [timeline["duration"]]
                for step, (m, s, em, es, text), end in zip(
                    steps, cues, ends, strict=True
                ):
                    self.assertEqual(
                        (60 * int(m) + int(s), 60 * int(em) + int(es)),
                        (step["at"], end),
                    )
                    caption = messages["tour_" + step["id"]]
                    self.assertEqual(html.unescape(text), caption)
                    self.assertIn(html.escape(caption), page)
                    for command in step["commands"]:
                        self.assertIn(html.escape(command), page)

    def test_no_empty_or_overlapping_chapters(self):
        for start in (0, -1, 10, 11):
            with (
                self.subTest(start=start),
                self.assertRaisesRegex(ValueError, "Chapter times"),
            ):
                steps = [
                    {"at": 0, "id": "intro", "commands": []},
                    {"at": start, "id": "add", "commands": []},
                ]
                build.build_tour(
                    {"steps": steps, "duration": 10},
                    {"tour_intro": "Intro"},
                    self.site / "test.vtt",
                )

    def test_blank_caption_cannot_ship(self):
        tour = {"steps": [{"at": 0, "id": "intro", "commands": []}], "duration": 4}
        with self.assertRaisesRegex(ValueError, "non-empty caption"):
            build.build_tour(tour, {"tour_intro": "  "}, self.site / "test.vtt")

    def test_transcript_distinguishes_commands_from_output(self):
        tour = {
            "duration": 6,
            "steps": [
                {
                    "id": "run",
                    "at": 0,
                    "commands": ["one < two", "a && b"],
                    "output": ["<one>", "two"],
                },
            ],
        }
        track = self.site / "run.vtt"
        rows = build.build_tour(tour, {"tour_run": "Read <one> & two"}, track)
        self.assertIn("<code>one &lt; two\na &amp;&amp; b</code>", rows)
        self.assertIn("<samp>&lt;one&gt;\ntwo</samp>", rows)
        self.assertIn("Read &lt;one&gt; &amp; two", track.read_text(encoding="utf-8"))
        self.assertNotIn("<one>", rows)

    def test_chapter_times_are_whole_seconds(self):
        for start in (False, 0.0, 1.5):
            with (
                self.subTest(start=start),
                self.assertRaisesRegex(ValueError, "Chapter times"),
            ):
                steps = [
                    {"at": 0, "id": "a", "commands": []},
                    {"at": start, "id": "b", "commands": []},
                ]
                build.build_tour(
                    {"steps": steps, "duration": 3},
                    {"tour_a": "A"},
                    self.site / "test.vtt",
                )

    def test_each_pair_installs_and_checks_the_same_two_versions(self):
        build.build(self.site)
        for path in (self.site / "index.html", self.site / "en/index.html"):
            page = path.read_text(encoding="utf-8")
            for elixir, otp in (("1.16.2", "26.2.3"), ("1.20.5", "28.5.0.11")):
                major = otp.split(".")[0]
                with self.subTest(path=path, otp=major):
                    self.assertIn(f'value="otp{major}"', page)
                    panel = page.split(
                        f'data-choice="pair" data-value="otp{major}">', 1
                    )[1].split("</details>", 1)[0]
                    check, install = [
                        html.unescape(c)
                        for c in re.findall(r"<code>(.*?)</code>", panel, re.S)
                    ]
                    self.assertEqual(
                        check,
                        f"vfox exec erlang@{otp} elixir@{elixir} -- elixir --version",
                    )
                    self.assertIn(
                        f"<samp>Elixir {elixir} (compiled with Erlang/OTP {major})</samp>",
                        panel,
                    )
                    self.assertEqual(
                        install.splitlines(),
                        [
                            f"USE_PREBUILT_OTP=true vfox install erlang@{otp}",
                            'eval "$(vfox activate bash)"',
                            f"vfox use -p erlang@{otp}",
                            f"vfox install elixir@{elixir}",
                            f"vfox use -p elixir@{elixir}",
                        ],
                    )
