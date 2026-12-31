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
    os = "linux",
    arch = "amd64",
    env = { HOME = "/home/u" },
})
local detect_elixir = require("detect_elixir")

-- A fake filesystem. files maps a path to its content, dirs maps a directory to
-- the names of its children, and commands maps a shell command to its output.
-- A file has the execute bit unless not_executable names it.
local files = {}
local dirs = {}
local commands = {}
local not_executable = {}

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
    local lines = commands[command]
    if lines == nil then
        local dir = command:match("^ls %-1 '(.*)' 2>/dev/null$")
        lines = dir and dirs[dir] or {}
        -- platform.is_executable asks the shell whether the file is one that test -x accepts.
        local probed = command:match("^test %-f '(.*)' && test %-x '%1' && echo yes$")
        if probed and files[probed] ~= nil and not not_executable[probed] then
            lines = { "yes" }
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

-- An Elixir install: its launcher, and a VERSION file or an elixir.app.
local function install(root, version)
    files[root .. "/bin/elixir"] = ""
    if version then
        files[root .. "/VERSION"] = version .. "\n"
    end
end

local function app(root, vsn)
    files[root .. "/bin/elixir"] = ""
    files[root .. "/lib/elixir/ebin/elixir.app"] = '{application,elixir,\n [{description,"elixir"},\n  {vsn,"'
        .. vsn
        .. '"},\n'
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

-- asdf and mise name the directory after the release, so the directory name
-- is the version, even without a VERSION file.
install("/home/u/.asdf/installs/elixir/1.16.2-otp-26", "1.16.2")
commands["command -v elixir 2>/dev/null"] = {}
dirs["/home/u/.asdf/installs/elixir"] = { "1.16.2-otp-26" }
app("/home/u/.local/share/mise/installs/elixir/1.17.0-otp-27", "1.17.0")
dirs["/home/u/.local/share/mise/installs/elixir"] = { "1.17.0-otp-27" }

-- A keg with the older libexec layout.
app("/opt/homebrew/opt/elixir/libexec", "1.18.4")
dirs["/opt/homebrew/opt"] = { "elixir" }
-- A keg of another prefix keeps its files at the top, with a VERSION file.
install("/usr/local/opt/elixir", "1.18.3")
dirs["/usr/local/opt"] = { "elixir" }

-- Debian and Ubuntu ship no VERSION file, only the elixir.app of the library.
app("/usr/lib/elixir", "1.14.0")
commands["command -v elixir 2>/dev/null"] = { "/usr/bin/elixir" }
commands["readlink -f '/usr/bin/elixir' 2>/dev/null"] = { "/usr/lib/elixir/bin/elixir" }

-- A directory whose name is not a version is skipped, and so is one without a launcher.
-- A name vfox would refuse to link (it must start with a letter or digit) is skipped too.
install("/home/u/.asdf/installs/elixir/bad name", "1.0.0")
install("/home/u/.asdf/installs/elixir/-1.0.0-otp-25", "1.0.0")
files["/home/u/.asdf/installs/elixir/1.15.0-otp-25/VERSION"] = "1.15.0\n"
dirs["/home/u/.asdf/installs/elixir"] = { "1.16.2-otp-26", "bad name", "-1.0.0-otp-25", "1.15.0-otp-25" }

local result = detect_elixir.find_all()
check(
    "Unix installs",
    table.concat({
        "1.14.0 /usr/lib/elixir (system Elixir)",
        "1.16.2-otp-26 /home/u/.asdf/installs/elixir/1.16.2-otp-26 (installed by asdf)",
        "1.17.0-otp-27 /home/u/.local/share/mise/installs/elixir/1.17.0-otp-27 (installed by mise)",
        "1.18.3 /usr/local/opt/elixir (installed by Homebrew)",
        "1.18.4 /opt/homebrew/opt/elixir/libexec (installed by Homebrew)",
    }, "\n"),
    found(result)
)

-- mise's aliases may sort before the version they point to. A mise link
-- whose target is outside installs/elixir is itself an installation.
files = {}
dirs = {}
commands = {}
local mise = "/home/u/.local/share/mise/installs/elixir"
local release = "1.16.2-otp-26"
dirs[mise] = { "1", "1.16", "global", "latest", release, "custom" }
for _, name in ipairs(dirs[mise]) do
    install(mise .. "/" .. name, "1.16.2")
end
for alias, target in pairs({
    ["1"] = "./" .. release,
    ["1.16"] = release,
    global = mise .. "/" .. release,
    latest = "./" .. release,
    custom = "/opt/custom-elixir",
}) do
    commands["readlink '" .. mise .. "/" .. alias .. "' 2>/dev/null"] = { target }
end
local linked = table.concat({
    release .. " " .. mise .. "/" .. release .. " (installed by mise)",
    "custom " .. mise .. "/custom (installed by mise)",
}, "\n")
check("only the real mise version and the external link", linked, found(plugin:Detect({})))

-- Only the selected mise tree is scanned, even if the default also has installs.
local getenv = os.getenv
local env = { HOME = "/home/u", MISE_DATA_DIR = "~/alt/mise", XDG_DATA_HOME = "~/data" }
os.getenv = function(name)
    return env[name]
end
local alt = "/home/u/alt/mise/installs/elixir"
local xdg = "/home/u/data/mise/installs/elixir"
for _, dir in ipairs({ alt, xdg }) do
    dirs[dir] = { release }
    install(dir .. "/" .. release, "1.16.2")
end
check(
    "expand MISE_DATA_DIR",
    release .. " " .. alt .. "/" .. release .. " (installed by mise)",
    found(plugin:Detect({}))
)
env.MISE_INSTALLS_DIR = "~/.local/share/mise/installs"
check("MISE_INSTALLS_DIR wins and keeps external links", linked, found(plugin:Detect({})))
env.MISE_INSTALLS_DIR, env.MISE_DATA_DIR = "", ""
check(
    "expand XDG_DATA_HOME",
    release .. " " .. xdg .. "/" .. release .. " (installed by mise)",
    found(plugin:Detect({}))
)
os.getenv = getenv

-- The current Homebrew formula links its top-level launcher into lib/elixir.
-- Only the inner root has the version metadata. Prefer it even with brew on PATH.
files = {}
dirs = {}
commands = {}
local brew = "/home/u/.linuxbrew"
local keg = brew .. "/opt/elixir"
dirs[brew .. "/opt"] = { "elixir" }
install(keg, nil)
app(keg .. "/lib/elixir", "1.20.5")
local expected = "1.20.5 " .. keg .. "/lib/elixir (installed by Homebrew)"
check("Homebrew off PATH", expected, found(plugin:Detect({})))
local cellar = brew .. "/Cellar/elixir/1.20.5/lib/elixir"
app(cellar, "1.20.5")
commands["command -v elixir 2>/dev/null"] = { brew .. "/bin/elixir" }
commands["readlink -f '" .. brew .. "/bin/elixir' 2>/dev/null"] = { cellar .. "/bin/elixir" }
check("Homebrew on PATH", expected, found(plugin:Detect({})))

-- A vfox install is never reported, even when PATH resolves to it.
files = {}
dirs = {}
commands = {}
install("/home/u/.version-fox/cache/elixir/v-1.99.0", "1.99.0")
commands["command -v elixir 2>/dev/null"] = { "/home/u/.version-fox/cache/elixir/v-1.99.0/bin/elixir" }
commands["readlink -f '/home/u/.version-fox/cache/elixir/v-1.99.0/bin/elixir' 2>/dev/null"] =
    { "/home/u/.version-fox/cache/elixir/v-1.99.0/bin/elixir" }
check("vfox install is skipped", "", found(detect_elixir.find_all()))

-- An install found on PATH is reported with its note, once.
files = {}
dirs = {}
commands = {}
install("/home/u/bin/elixir-src", "1.19.0")
commands["command -v elixir 2>/dev/null"] = { "/home/u/bin/elixir-src/bin/elixir" }
commands["readlink -f '/home/u/bin/elixir-src/bin/elixir' 2>/dev/null"] = { "/home/u/bin/elixir-src/bin/elixir" }
check("PATH install", "1.19.0 /home/u/bin/elixir-src (found on PATH)", found(detect_elixir.find_all()))

-- The plugin itself exposes Detect, which returns the same list.
local hook = plugin:Detect({})
check("Detect hook", "1.19.0 /home/u/bin/elixir-src (found on PATH)", found(hook))

-- A launcher without the execute bit is no installation: vfox cannot link it, so
-- link --detect must not offer it. The installations beside it are still found.
files = {}
dirs = {}
commands = {}
not_executable = {}
install("/home/u/.asdf/installs/elixir/1.18.4-otp-26", "1.18.4")
install("/home/u/.asdf/installs/elixir/1.19.4-otp-26", "1.19.4")
not_executable["/home/u/.asdf/installs/elixir/1.19.4-otp-26/bin/elixir"] = true
install("/home/u/.asdf/installs/elixir/1.20.5-otp-27", "1.20.5")
dirs["/home/u/.asdf/installs/elixir"] = { "1.18.4-otp-26", "1.19.4-otp-26", "1.20.5-otp-27" }
check(
    "a launcher without the execute bit is skipped",
    table.concat({
        "1.18.4-otp-26 /home/u/.asdf/installs/elixir/1.18.4-otp-26 (installed by asdf)",
        "1.20.5-otp-27 /home/u/.asdf/installs/elixir/1.20.5-otp-27 (installed by asdf)",
    }, "\n"),
    found(detect_elixir.find_all())
)
