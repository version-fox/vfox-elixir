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
local platform = require("platform")
-- Older releases allowed cmd metacharacters in the home directory.
local sdk = [[C:\Users\A B!%TEMP%\版本\cache\elixir\v-myex\elixir-myex]]
RUNTIME.pluginDirPath = [[D:\O'Brien!%TEMP%\plugin\elixir]]
local ctx = { main = { path = sdk, version = "myex" } }
local state = { calls = 0, exit = 0 }
local files = {}
platform.file_exists = function(path)
    return files[path] == true
end
os.execute = function(command)
    state.calls = state.calls + 1
    assert(not command:find("%TEMP%", 1, true) and not command:find("!"), "cmd.exe must not expand paths")
    for _, path in ipairs({ RUNTIME.pluginDirPath .. [[\lib\uninstall.ps1]], sdk }) do
        assert(command:find(table.concat({ path:byte(1, -1) }, ","), 1, true), "missing literal path: " .. path)
    end
    return state.exit
end

files[sdk .. [[\Uninstall.exe]]] = true
plugin:PreUninstall(ctx)
RUNTIME.osType = "windows"
plugin:PreUninstall({
    main = { version = "1.18.4-otp-27", path = [[C:\cache\elixir\v-1.18.4-otp-27\elixir-1.18.4-otp-27]] },
})
assert(state.calls == 0, "Unix and hex.pm have no installer to clean up")
plugin:PreUninstall(ctx)
assert(state.calls == 1, "check ownership even for a named copy")

state.exit = 1
assert(not pcall(plugin.PreUninstall, plugin, ctx), "do not remove the SDK after cleanup failed")
