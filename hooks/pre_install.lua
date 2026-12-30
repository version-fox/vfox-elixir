-- Copyright 2026 vfox-elixir contributors
--
-- Licensed under the Apache License, Version 2.0 (the "License");
-- you may not use this file except in compliance with the License.
-- You may obtain a copy of the License at
--
--   http://www.apache.org/licenses/LICENSE-2.0
--
-- Unless required by applicable law or agreed to in writing, software
-- distributed under the License is distributed on an "AS IS" BASIS,
-- WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
-- See the License for the specific language governing permissions and
-- limitations under the License.

local elixirUtils = require("elixir_utils")
local platform = require("platform")

--- Returns some pre-installed information, such as version number, download address, local files, etc.
--- The source tarball of a release, or the prebuilt zip of hex.pm when
--- VFOX_ELIXIR_MIRROR=hex, with the SHA-256 that builds.txt publishes for it.
--- On Windows no download is named: PostInstall runs the installer, which vfox
--- cannot download itself.
--- @param ctx table Context information; ctx.version is the version the user typed
--- @return table Version information
function PLUGIN:PreInstall(ctx)
    local elixir_version = ctx.version
    if elixir_version == nil or elixir_version == "" then
        error("You must provide a version number for Elixir, eg: vfox install elixir@1.16.2")
    end
    if not elixirUtils.is_version_name(elixir_version) then
        error("Invalid Elixir version. Use a release or build name, for example 1.16.2 or main-otp-26.")
    end

    print("You will install the elixir version is " .. elixir_version)

    -- vfox replaces version with the copy name for --as, but passes note unchanged to PostInstall.
    local install = { version = elixir_version, note = elixir_version }
    if elixirUtils.use_hex_mirror() then
        elixirUtils.check_hex_mirror_platform()
        local otp_release = elixirUtils.check_hex_build(elixir_version)
        install.url = elixirUtils.get_hex_prebuild_url(elixir_version)
        -- builds.txt publishes the SHA-256 of the zip. vfox checks the zip against it before it unpacks
        -- it. nil, for a build that the index has no value for, makes vfox warn and skip the check.
        install.sha256 = elixirUtils.get_hex_prebuild_sha256(elixir_version)
        print("Download URL: " .. install.url)
        -- The warning for a name without an OTP suffix is printed by PostInstall,
        -- once the build is downloaded: here the name may not exist (issue #35).
        if otp_release then
            print("This build needs Erlang/OTP " .. otp_release .. ".")
        end
    elseif platform.is_windows() then
        elixirUtils.check_windows_version(elixir_version)
    else
        elixirUtils.check_version_existence(elixir_version)
        install.url = "https://github.com/elixir-lang/elixir/archive/refs/tags/v" .. elixir_version .. ".tar.gz"
        print("Download URL: " .. install.url)
    end
    return install
end
