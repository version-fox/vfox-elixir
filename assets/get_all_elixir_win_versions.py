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
import json
import re

import requests

from get_all_elixir_versions import version_sort_key


# fetch version: -> https://docs.github.com/en/rest/releases/releases?apiVersion=2022-11-28
# github api has rate limt
# prefer use local version file
def update_all_version_from_github_api():
    all_version = []
    for page in range(1, 10):
        url = f"https://api.github.com/repos/elixir-lang/elixir/releases?page={page}&per_page=100"
        response = requests.get(url, timeout=30)
        # Stop with an error, as the Unix script does: keeping the old JSON
        # would make the workflow report success with stale versions.
        if response.status_code != 200:
            raise RuntimeError(f"GitHub API answered {response.status_code} for {url}")
        data = response.json()
        all_version = all_version + data

    with open(
        "elixir_windows_versions_from_github_api.json", "w", encoding="utf-8"
    ) as file:
        json.dump(all_version, file, indent=4)


def get_all_version():
    version_set = set()
    with open(
        "elixir_windows_versions_from_github_api.json", "r", encoding="utf-8"
    ) as file:
        data = json.load(file)
        for item in data:
            tag = re.fullmatch(r"v(\d+\.\d+\.\d+(?:-rc\.\d+)?)", item["tag_name"])
            if not tag:
                continue
            for asset in item["assets"]:
                # GitHub also serves installers as application/octet-stream.
                installer = re.fullmatch(r"elixir-otp-(\d+)\.exe", asset["name"])
                if installer:
                    version_set.add((tag[1], int(installer[1])))
    return version_set


if __name__ == "__main__":
    update_all_version_from_github_api()
    versions = sorted(
        get_all_version(),
        key=lambda item: (version_sort_key(item[0]), item[1]),
        reverse=True,
    )
    with open("versions_win.txt", "w", encoding="utf-8") as file:
        for release, otp in versions:
            file.write(f"{release}-elixir-otp-{otp}\n")
