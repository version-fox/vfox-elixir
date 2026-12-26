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
"""Fetch all Elixir versions from GitHub API and save to a local file."""

import json
import re
import requests
from packaging import version


# fetch version: -> https://api.github.com/repos/elixir-lang/elixir/tags?per_page=100&sort=pushed
# github api has rate limt
# prefer use local version file
def update_all_version_from_github_api():
    """Fetch all Elixir version tags from GitHub API and save to local JSON file.

    Makes paginated requests to GitHub API to retrieve all available Elixir version tags.
    The fetched data is saved to 'elixir_versions_from_github_api.json' for local use
    to avoid hitting GitHub API rate limits on subsequent runs.

    Note:
        GitHub API has rate limits, so prefer using the local version file when possible.
    """
    all_version = []
    for page in range(1, 10):
        url = (
            f"https://api.github.com/repos/elixir-lang/elixir/tags"
            f"?per_page=100&sort=pushed&page={page}"
        )
        response = requests.get(url, timeout=30)
        # Stop with an error: a silent return would keep the old JSON file and
        # the workflow would commit nothing, while reporting success.
        if response.status_code != 200:
            raise RuntimeError(f"GitHub API answered {response.status_code} for {url}")
        data = response.json()
        all_version = all_version + data

    with open("elixir_versions_from_github_api.json", "w", encoding="utf-8") as file:
        json.dump(all_version, file, indent=4)


def get_all_version():
    """Extract all Elixir version numbers from GitHub API data.

    Reads the local JSON file containing GitHub API response data and extracts
    version numbers from tarball URLs that contain 'refs/tags/v' pattern.

    Returns:
        set: A set of version strings extracted from the GitHub API data.
    """
    version_set = set()
    with open("elixir_versions_from_github_api.json", "r", encoding="utf-8") as file:
        data = json.load(file)
        for item in data:
            if "refs/tags/" not in item["tarball_url"]:
                continue
            split_info = item["tarball_url"].split("refs/tags/v")
            if len(split_info) > 1:
                version_str = split_info[1]
                version_set.add(version_str)
    return version_set


def version_sort_key(name):
    """vfox picks the first entry for latest. Sort each group newest first."""
    rolling = re.fullmatch(r"(\d+\.\d+)-latest", name)
    if rolling:
        return (1, version.parse(rolling[1]), name)
    try:
        parsed = version.parse(name)
    except version.InvalidVersion:
        return (0, name)
    return (2 if parsed.is_prerelease else 3, parsed, name)


if __name__ == "__main__":
    update_all_version_from_github_api()
    versions = sorted(get_all_version(), key=version_sort_key, reverse=True)
    with open("versions.txt", "w", encoding="utf-8") as file:
        for name in versions:
            file.write(name + "\n")
