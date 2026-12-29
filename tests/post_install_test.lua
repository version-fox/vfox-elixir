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

-- The build itself runs in tests/post_install_layouts.lua, which can run a
-- shell. Here we verify the compiler selection and command before make runs.
local test = require("vfox.test")
local plugin = test.load({ os = "linux", arch = "amd64", env = { HOME = "/home/u" } })

local compilers = {}
io.popen = function(command, mode)
    local lines = command:find("find '/opt/sdks/erlang' ", 1, true) and compilers or {}
    local index = 0
    return {
        read = function()
            index = index + 1
            return lines[index]
        end,
        close = function()
            return true
        end,
    }
end

local ok, err = pcall(function()
    plugin:PostInstall({
        sdkInfo = { elixir = { path = "/home/u/.version-fox/cache/elixir/v-1.16.2/elixir-1.16.2", version = "1.16.2" } },
    })
end)
assert(not ok and tostring(err):find("Erlang/OTP was not found", 1, true), "no Erlang: " .. tostring(err))

-- A path with a space is refused before the Erlang/OTP lookup, which runs a
-- shell, because Elixir's Makefile cannot take it (issue #31).
ok, err = pcall(function()
    plugin:PostInstall({
        sdkInfo = { elixir = { path = "/home/u/vfox home/cache/elixir/v-1.16.2/elixir-1.16.2", version = "1.16.2" } },
    })
end)
assert(not ok and tostring(err):find("cannot run in", 1, true), "space in path: " .. tostring(err))

-- Pass the Elixir version through the hook and announce the compiler that
-- make will actually see. OTP 29 is newer but cannot build Elixir 1.16.
local path = "/opt/sdks/ex/v-1.16.2/elixir-1.16.2"
local ctx = { sdkInfo = { elixir = { path = path, version = "1.16.2" } } }
local bin = "/opt/sdks/erlang/v-26.2.5.21/erlang-26.2.5.21/release/bin"
local unsupported = "/opt/sdks/erlang/v-29.0.6/erlang-29.0.6/release/bin/erlc"
local events = {}
local original_print = print
print = function(message)
    table.insert(events, message)
end
os.execute = function(command)
    table.insert(events, command)
    return 0
end
compilers = { bin .. "/erlc", unsupported }
plugin:PostInstall(ctx)
print = original_print
assert(events[1] == "Using Erlang/OTP compiler: " .. bin .. "/erlc", tostring(events[1]))
local expected = "cd '" .. path .. "' && PATH='" .. bin .. [[':"$PATH" make]]
assert(events[2] == expected, tostring(events[2]))
assert(#events == 2, "expected one compiler announcement and one make invocation")

-- A named copy must use the same compiler in its own directory.
local copy = "/opt/sdks/ex/v-old/elixir-old"
plugin:PostInstall({ sdkInfo = { elixir = { path = copy, version = "old", note = "1.16.2" } } })
assert(events[3] == "cd '" .. copy .. "' && PATH='" .. bin .. [[':"$PATH" make]], tostring(events[3]))

compilers = { unsupported }
ok, err = pcall(function()
    plugin:PostInstall(ctx)
end)
assert(not ok and tostring(err):find("1.16.2 requires Erlang/OTP 24 to 26", 1, true), tostring(err))
assert(#events == 3, "must not run make with an unsupported OTP")
