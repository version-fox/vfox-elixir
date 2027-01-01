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

local plugin = require("vfox.test").load({ os = "linux", arch = "amd64" })
local file = "/project/.exenv-version"
local installed = { "1.18.4-otp-26", "1.18.4-otp-28", "1.18.10-elixir-otp-27", "1.180.1", "1.19.0" }
local function check(text, expected, strategy)
    io.open = function(path)
        assert(path == file)
        if text then
            return {
                read = function()
                    return text
                end,
                close = function() end,
            }
        end
    end
    local result = plugin:ParseLegacyFile({
        filename = ".exenv-version",
        filepath = file,
        installedVersions = installed,
        strategy = strategy or "specified",
    })
    assert(result.version == expected, "expected " .. expected .. ", got " .. tostring(result.version))
end

check("\239\187\191\r\n \t\n 1.18.4 \r\n1.19.0", "1.18.4-otp-28")
check("1.18.4-otp-26", "1.18.4-otp-26")
check("1.19.0", "1.19.0")
local limit = "1.19.0\n" .. string.rep("x", 4089)
check(limit, "1.19.0")
check(limit .. "x", "")
check("1.18.5\n1.19.0", "")
check(" \r\n\t", "")
check(nil, "")
check("1.18", "")
check("1", "1.180.1", "latest_installed")
check("1.18", "1.18.10-elixir-otp-27", "latest_installed")
check("1.17", "", "latest_installed")
check("1.18.4", "1.18.4-otp-28", "latest_installed")
RUNTIME.osType = "windows"
check("\255\254" .. ("\r\n1.18.10\r\n"):gsub("(.)", "%1\000"), "1.18.10-elixir-otp-27")
check("\254\255" .. ("1.18.4"):gsub("(.)", "\000%1"), "1.18.4-otp-28")
check("\255\2541\001.\0001\0008\000.\0004\000", "")
check("\255\2541\000.\0001\0008\000.\0004", "")

local releases = "1.18.10-elixir-otp-27\n1.18.4-elixir-otp-26\n"
require("http").get = function()
    return { status_code = 200, body = releases }
end
check("1.18", "1.18.10-elixir-otp-27", "latest_available")
releases = "1.18.11-elixir-otp-27\n" .. releases
check("1.18", "", "latest_available")
