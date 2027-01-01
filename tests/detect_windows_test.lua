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
    env = {
        USERPROFILE = "C:\\Users\\John Doe",
        LOCALAPPDATA = "C:\\Users\\John Doe\\AppData\\Local",
        ProgramFiles = "C:\\Program Files",
    },
})
local detect_elixir = require("detect_elixir")

-- A fake filesystem with Windows paths. dirs holds the children of a directory,
-- links its reparse points, and commands the output of a command.
local files = {}
local dirs = {}
local links = {}
local commands = {}

io.open = function(path, mode)
    local content = files[path]
    if content == nil then
        return nil
    end
    return {
        read = function(_, what)
            if what == "*a" then
                return content
            end
            return nil
        end,
        close = function()
            return true
        end,
    }
end

io.popen = function(command, mode)
    local literal = command:gsub("%%SystemRoot%%", "")
    assert(not literal:find("%%") and not literal:find("!"), "cmd.exe can expand variables inside quotes: " .. command)
    local lines = commands[command]
    if lines == nil then
        local dir = command:match('^dir /b /ad "(.*)" 2>nul$')
        lines = dir and dirs[dir] or {}
        local root, script = command:match('^set "VFOX_ELIXIR_DIR=([^"]+)" && .- -Command "(.*)" 2>nul$')
        if root then
            assert(script:find("-LiteralPath $env:VFOX_ELIXIR_DIR", 1, true))
            assert(script:find("$_.Target", 1, true) and not script:find(root, 1, true))
            for _, name in ipairs(dirs[root] or {}) do
                local target = links[root] and links[root][name]
                table.insert(lines, name .. "|" .. (target or ""))
            end
        end
    end
    local index = 0
    -- The handle as io.popen gives it on Windows in vfox 1.1.0: read returns one
    -- line per call, and nil after the last one. There is no lines method.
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

-- An installer's layout on Windows: the launcher bin\elixir.bat and a VERSION file.
local function install(root, version)
    files[root .. "\\bin\\elixir.bat"] = ""
    files[root .. "\\VERSION"] = version .. "\r\n"
end

local function found(entries)
    local lines = {}
    for _, entry in ipairs(entries) do
        table.insert(lines, entry.version .. " " .. entry.path .. " (" .. (entry.note or "") .. ")")
    end
    return table.concat(lines, "\n")
end

local function check(label, expected, actual)
    if expected ~= actual then
        error(label .. "\nexpected:\n" .. expected .. "\ngot:\n" .. actual, 2)
    end
end

-- Scoop lists the version directories, then current, a link to one of them.
install("C:\\Users\\John Doe\\scoop\\apps\\elixir\\1.16.2", "1.16.2")
install("C:\\Users\\John Doe\\scoop\\apps\\elixir\\current", "1.16.2")
dirs["C:\\Users\\John Doe\\scoop\\apps\\elixir"] = { "1.16.2", "current" }

-- The official installer's default directory.
install("C:\\Program Files\\Elixir", "1.15.7")

-- mise names its Windows installs after the release and the OTP release.
install("C:\\Users\\John Doe\\AppData\\Local\\mise\\installs\\elixir\\1.16.2-elixir-otp-26", "1.16.2")
dirs["C:\\Users\\John Doe\\AppData\\Local\\mise\\installs\\elixir"] = { "1.16.2-elixir-otp-26" }

-- where lists the vfox install first, which must not be reported; the installer
-- directory it lists next is already found.
install("C:\\Users\\John Doe\\.version-fox\\cache\\elixir\\v-1.99.0", "1.99.0")
commands["where elixir 2>nul"] = {
    "C:\\Users\\John Doe\\.version-fox\\cache\\elixir\\v-1.99.0\\bin\\elixir.bat",
    "C:\\Program Files\\Elixir\\bin\\elixir.bat",
}

local result = detect_elixir.find_all()
check(
    "Windows installs",
    table.concat({
        "1.15.7 C:\\Program Files\\Elixir (system Elixir)",
        "1.16.2 C:\\Users\\John Doe\\scoop\\apps\\elixir\\1.16.2 (installed by Scoop)",
        "1.16.2-elixir-otp-26 C:\\Users\\John Doe\\AppData\\Local\\mise\\installs\\elixir\\1.16.2-elixir-otp-26 (installed by mise)",
    }, "\n"),
    found(result)
)

local hook = plugin:Detect({})
check("Detect hook", found(result), found(hook))

-- A native mise install has aliases before the real directory. A junction can
-- have an absolute target, and a symlink can have a relative one. A short name
-- alone does not make a directory an alias.
files = {}
dirs = {}
commands = {}
local mise = [[C:\Users\John Doe\AppData\Local\mise\installs\elixir]]
dirs[mise] = { "1", "1.18", "global", "1.18.4", "2", "custom", "outside", "%TEMP%!" }
for _, name in ipairs(dirs[mise]) do
    install(mise .. "\\" .. name, "1.18.4")
end
links[mise] = {
    ["1"] = [[C:/USERS/John Doe/AppData/Local/mise/installs/elixir/1.18.4/]],
    ["1.18"] = [[.\1.18.4]],
    global = "custom", -- first hop only: custom itself points outside mise
    custom = [[D:\Other Elixir\1.18.4]],
    outside = [[..\external\1.18.4]],
}
check(
    "only real directories and mise links to external installs",
    table.concat({
        "1.18.4 " .. mise .. "\\1.18.4 (installed by mise)",
        "2 " .. mise .. "\\2 (installed by mise)",
        "custom " .. mise .. "\\custom (installed by mise)",
        "outside " .. mise .. "\\outside (installed by mise)",
    }, "\n"),
    found(plugin:Detect({}))
)

-- The Windows runner can put mise on a different drive. Keep the directory
-- literal even with quotes and wildcard characters, and do not rediscover the
-- alias on PATH under the unsuffixed name in VERSION.
local getenv = os.getenv
local data_dir = "D:\\O'Neil & Co\\[mise]"
local overrides = {}
os.getenv = function(name)
    if name == "MISE_DATA_DIR" then
        return data_dir
    end
    return overrides[name] or getenv(name)
end
mise = data_dir .. [[\installs\elixir]]
local release = "1.19.5-elixir-otp-28"
dirs[mise] = { "1.19", release }
install(mise .. "\\1.19", "1.19.5")
install(mise .. "\\" .. release, "1.19.5")
links[mise] = { ["1.19"] = [[\\?\]] .. mise .. "\\" .. release }
commands["where elixir 2>nul"] = { mise .. [[\1.19\bin\elixir.bat]] }
check("MISE_DATA_DIR", release .. " " .. mise .. "\\" .. release .. " (installed by mise)", found(plugin:Detect({})))

data_dir = [[\\server\share\mise]]
mise = data_dir .. [[\installs\elixir]]
dirs[mise] = { "1", release }
install(mise .. [[\1]], "1.19.5")
install(mise .. "\\" .. release, "1.19.5")
links[mise] = { ["1"] = [[\\?\UNC\SERVER\share\mise\installs\elixir\]] .. release }
commands = {}
local expected = release .. " " .. mise .. "\\" .. release .. " (installed by mise)"
check("UNC alias", expected, found(plugin:Detect({})))

data_dir = ""
overrides.XDG_DATA_HOME = [[\\server\share]]
check("XDG_DATA_HOME overrides LOCALAPPDATA", expected, found(plugin:Detect({})))

data_dir = [[D:\%TEMP%\!name!]]
check("cmd.exe expansions are not used as paths", "", found(plugin:Detect({})))
overrides.MISE_TILDE_HOME = [[\\server\share]]
overrides.MISE_INSTALLS_DIR = [[~\mise/installs]]
check("expand MISE_INSTALLS_DIR and skip UNC aliases", expected, found(plugin:Detect({})))
