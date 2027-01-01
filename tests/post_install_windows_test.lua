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

local test = require("vfox.test")

local plugin = test.load({
    os = "windows",
    arch = "amd64",
    env = { USERPROFILE = "C:\\Users\\u" },
})

-- Keep the verifier, installer and cleanup calls separate. The offline VM has
-- no subprocesses, so supply PowerShell's output for the downloaded file.
local url = "https://github.com/elixir-lang/elixir/releases/download/v1.19.5/elixir-otp-26.exe"
local digest = "0b586be73836aa61e83650fafc404f7f9c727faf07d2d4928a3534ec1202746f"
local checksum = digest .. "  elixir-otp-26.exe\r\n"
local ctx = {
    sdkInfo = {
        elixir = {
            path = "C:\\Users\\u\\cache\\elixir\\v-1.19.5-elixir-otp-26\\elixir-1.19.5-elixir-otp-26",
            version = "1.19.5-elixir-otp-26",
        },
    },
}
local http = require("http")
local result = {}
http.get = function(request)
    assert(request.url == url .. ".sha256sum", "wrong checksum URL")
    return { status_code = result.status or 200, body = result.body }
end
http.download_file = function(request, path)
    assert(request.url == url, "wrong installer URL")
    result.download = path
    return result.download_error
end
io.popen = function(command)
    assert(command:find("SHA256]::Create().ComputeHash(", 1, true), "wrong digest command: " .. command)
    assert(command:find("OpenRead('" .. result.download:gsub("'", "''") .. "')", 1, true), "wrong installer path")
    local line = result.hash
    return {
        read = function()
            local value = line
            line = nil
            return value
        end,
        close = function()
            return true
        end,
    }
end
os.execute = function(command)
    table.insert(result.commands, command)
    return result.exit or 0
end
os.remove = function(path)
    result.removed = path
    return true
end

local function run(case, expected_error)
    result = case
    result.commands = {}
    local ok, err = pcall(function()
        plugin:PostInstall(ctx)
    end)
    assert(result.download == result.removed, "a partial or complete installer was left on disk")
    if not expected_error then
        assert(ok, tostring(err))
    else
        assert(not ok and tostring(err):find(expected_error, 1, true), expected_error .. ": " .. tostring(err))
    end
    return tostring(err)
end

run({ body = checksum, hash = digest:upper() })
assert(#result.commands == 1 and result.commands[1]:find('" /S /D=', 1, true), "verified installer runs silently once")

-- cmd.exe must preserve the quoted executable and pass a literal, unquoted NSIS destination.
local plugin_dir = RUNTIME.pluginDirPath
RUNTIME.pluginDirPath = [[C:\tools (x86)\plugin\elixir]]
local original = ctx.sdkInfo.elixir
ctx.sdkInfo.elixir = { path = [[C:\tools (x86)\cache\elixir]], version = original.version }
run({ body = checksum, hash = digest })
assert(
    result.commands[1]
        == [[@"C:\tools (x86)\plugin\elixir\1.19.5-elixir-otp-26.exe" /S /D=C:\tools ^(x86^)\cache\elixir]],
    result.commands[1]
)
RUNTIME.pluginDirPath = plugin_dir

-- vfox changes version to the copy name, but the installer and its checksum still belong to the release.
local release = plugin:PreInstall({ version = original.version })
local copy = [[C:\Users\u\cache\elixir\v-myex\elixir-myex]]
ctx.sdkInfo.elixir = { path = copy, version = "myex", note = release.note }
run({ body = checksum, hash = digest })
assert(result.commands[1]:find("/D=" .. copy, 1, true), "install into the copy directory")
ctx.sdkInfo.elixir = original

-- A failed installer stops the install with a message that names no exit code:
-- the value of os.execute is not the installer's exit status (issue #37).
local err = run({ body = checksum, hash = digest, exit = 3 }, "Elixir installer failed")
assert(not err:find("exit code", 1, true), "the message names an exit code: " .. err)
assert(#result.commands == 1 and result.commands[1]:find('" /S /D=', 1, true), "the installer runs silently once")

run({ body = checksum, hash = string.rep("0", 64) }, "SHA-256 mismatch")
assert(result.download and #result.commands == 0, "mismatched installer must not run")
run({ body = checksum }, "Could not compute SHA-256")
assert(result.download and #result.commands == 0, "unverified installer must not run")
run({ body = checksum, download_error = "interrupted" }, "Downloading the installer failed")
assert(result.download and #result.commands == 0, "partial installer must not run")

for _, body in ipairs({ digest .. "  other.exe", digest:sub(2) .. "  elixir-otp-26.exe", checksum .. checksum }) do
    run({ body = body }, "Invalid SHA-256")
    assert(not result.download and #result.commands == 0, "invalid checksum must stop the download")
end
run({ status = 404 }, "HTTP status 404")
assert(not result.download and #result.commands == 0, "missing checksum must stop the download")

-- PostInstall can also be called directly by another plugin host. Refuse unsafe
-- installer names and unquoted NSIS destinations before writing any file.
ctx.sdkInfo.elixir = { path = copy, version = [[1.19\other-elixir-otp-26]] }
run({}, "does not match")
for _, path in ipairs({ [[C:\sdk (x86)&tools]], [[C:\%CACHE%]], [[C:\sdk^dir]], [[C:\sdk!dir]] }) do
    ctx.sdkInfo.elixir = { path = path, version = original.version }
    run({ body = checksum, hash = digest }, "install path")
    assert(not result.download and #result.commands == 0, "unsafe NSIS path: " .. path)
end
