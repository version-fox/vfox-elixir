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
"""Run both generators against offline GitHub responses and inspect their files."""

import runpy
import unittest
from contextlib import chdir
from itertools import chain, repeat
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import Mock, patch


def generate(script, data, output):
    path = Path(__file__).with_name(script).resolve()
    with TemporaryDirectory() as directory, chdir(directory):
        with patch("requests.get") as get:
            get.return_value = Mock(status_code=200)
            get.return_value.json.side_effect = chain([data], repeat([]))
            runpy.run_path(str(path), run_name="__main__")
        return Path(output).read_text().splitlines()


class VersionLists(unittest.TestCase):
    def test_stable_releases_before_candidates_and_rolling_tags(self):
        tags = [
            "v1.21-latest",
            "v1.21.0-rc.0",
            "v1.20.2",
            "v1.9-latest",
            "v1.20.10",
            "v1.9.0",
            "v1.20.0-rc.2",
            "v1.20.0-rc.10",
            "main-latest",
        ]
        data = [
            {"name": tag, "tarball_url": f"https://example.org/refs/tags/{tag}"}
            for tag in tags
        ]
        self.assertEqual(
            generate("get_all_elixir_versions.py", data, "versions.txt"),
            [
                "1.20.10",
                "1.20.2",
                "1.9.0",
                "1.21.0-rc.0",
                "1.20.0-rc.10",
                "1.20.0-rc.2",
                "1.21-latest",
                "1.9-latest",
            ],
        )

    def test_windows_matches_release_tags_and_installer_names(self):
        def release(tag, mime, *names):
            return {
                "tag_name": tag,
                "assets": [
                    {
                        "name": name,
                        "content_type": mime,
                        "browser_download_url": f"https://example.org/releases/download/{tag}/{name}",
                    }
                    for name in names
                ],
            }

        binary = "application/octet-stream"
        exe = "application/x-ms-dos-executable"
        data = [
            release("main-latest", exe, "elixir-otp-30.exe"),
            release("v1.21-latest", exe, "elixir-otp-30.exe"),
            release("v1.21.0-rc.0", "application/x-msdownload", "elixir-otp-29.exe"),
            release("v1.19.5", exe, "elixir-otp-28.exe"),
            release("v1.20.5", binary, "elixir-otp-9.exe", "elixir-otp-28.exe"),
            release("v1.20.10", binary, "elixir-otp-29.exe"),
            release("v1.19.5-rc.2", exe, "elixir-otp-29.exe"),
            release("v1.21.0", exe, "other.exe", "elixir-otp-28.exe.sha256sum"),
        ]
        self.assertEqual(
            generate("get_all_elixir_win_versions.py", data, "versions_win.txt"),
            [
                "1.20.10-elixir-otp-29",
                "1.20.5-elixir-otp-28",
                "1.20.5-elixir-otp-9",
                "1.19.5-elixir-otp-28",
                "1.21.0-rc.0-elixir-otp-29",
                "1.19.5-rc.2-elixir-otp-29",
            ],
        )
