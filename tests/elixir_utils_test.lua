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

-- Command output by exact command line; a command not listed prints nothing.
local commands = {}
io.popen = function(command, mode)
    local lines = commands[command] or {}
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

local plugin = test.load({
    os = "linux",
    arch = "amd64",
    env = { HOME = "/home/u" },
})
local elixir_utils = require("elixir_utils")

local function check(actual, expected, label)
    assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

-- The Windows installer names: the split is on the last -elixir-otp-, so a
-- release candidate keeps its suffix.
local release, installer = elixir_utils.windows_installer_parts("1.16.2-elixir-otp-26")
check(release, "1.16.2", "release")
check(installer, "elixir-otp-26.exe", "installer")
release, installer = elixir_utils.windows_installer_parts("1.19.0-rc.2-elixir-otp-28")
check(release, "1.19.0-rc.2", "release candidate")
check(installer, "elixir-otp-28.exe", "candidate installer")
check(elixir_utils.windows_installer_parts("1.16.2"), nil, "no OTP release")
check(elixir_utils.windows_installer_parts("main-otp-26"), nil, "not a release")
check(
    elixir_utils.windows_download_url("1.19.0-rc.2-elixir-otp-28"),
    "https://github.com/elixir-lang/elixir/releases/download/v1.19.0-rc.2/elixir-otp-28.exe",
    "download URL"
)

-- The installer path is quoted, the /D= directory is not.
check(
    elixir_utils.windows_install_command(
        "C:\\Users\\John Doe\\plugin\\1.16.2.exe",
        "C:\\Users\\John Doe\\cache\\elixir"
    ),
    '@"C:\\Users\\John Doe\\plugin\\1.16.2.exe" /S /D=C:\\Users\\John Doe\\cache\\elixir',
    "installer command"
)

-- The build runs in the source directory, with the given Erlang/OTP first on PATH.
check(
    elixir_utils.build_command("/home/u/my elixir/v-1.16.2", "/opt/erl bin"),
    "cd '/home/u/my elixir/v-1.16.2' && PATH='/opt/erl bin':\"$PATH\" make",
    "build with Erlang"
)
check(elixir_utils.build_command("/x", nil), "cd '/x' && make", "build without Erlang")
check(elixir_utils.build_command("/x/it's", nil), "cd '/x/it'\\''s' && make", "quoted quote")

-- Derive the root from the vfox layout, not from an ancestor called cache.
check(
    elixir_utils.install_root("/home/u/.version-fox/cache/elixir/v-1.16.2/elixir-1.16.2"),
    "/home/u/.version-fox/cache",
    "cache root"
)
check(
    elixir_utils.install_root("/srv/cache/vfox/cache/elixir/v-1.16.2/elixir-1.16.2"),
    "/srv/cache/vfox/cache",
    "actual nested cache root"
)
check(elixir_utils.install_root("/opt/elixir/v-1.16.2/elixir-1.16.2"), "/opt", "custom SDK root")
check(
    elixir_utils.install_root("/var/cache/sdks/elixir/v-1.16.2/elixir-1.16.2"),
    "/var/cache/sdks",
    "custom SDK root below an unrelated cache"
)
check(elixir_utils.install_root("/elixir/v-1.16.2/elixir-1.16.2"), "/", "filesystem root")
check(elixir_utils.install_root("/opt/sdks/ex/v-1.16.2/elixir-1.16.2"), "/opt/sdks", "SDK alias")
check(elixir_utils.install_root("/ex/v-1.16.2/elixir-1.16.2"), "/", "alias at filesystem root")
check(elixir_utils.install_root("/opt/sdks/ex/v-1.16.2/elixir-1.16.3"), nil, "mismatched version")
check(elixir_utils.install_root("/opt/sdks/ex/v-1.16.2/ex-1.16.2"), nil, "wrong plugin name")
check(elixir_utils.install_root("/home/u/.local/share/mise/installs/elixir/1.16.2"), nil, "mise layout")
check(elixir_utils.install_root("/var/cache/sdks/elixir/v-1.16.2/other"), nil, "non-vfox layout")

-- The hex.pm zip of a release carries the v of its tag, a branch does not.
check(
    elixir_utils.get_hex_prebuild_url("1.16.2-otp-26"),
    "https://builds.hex.pm/builds/elixir/v1.16.2-otp-26.zip",
    "release zip"
)
check(
    elixir_utils.get_hex_prebuild_url("main-otp-26"),
    "https://builds.hex.pm/builds/elixir/main-otp-26.zip",
    "branch zip"
)

-- erlc is looked for on PATH first, then in vfox's Erlang/OTP, then in mise.
commands["command -v erlc 2>/dev/null"] = { "/usr/local/bin/erlc" }
check(elixir_utils.find_erlang_bin("/home/u/.version-fox/cache"), "/usr/local/bin", "on PATH")

-- In vfox's cache a source build's release/bin wins over bootstrap/, whatever
-- the order of the list: OTP's bootstrap erl has no make module.
local function find_in(root)
    return "find '" .. root .. [[' -maxdepth 6 -name erlc -exec test -f {} \; -exec test -x {} \; -print 2>/dev/null]]
end
local cache_find = find_in("/home/u/.version-fox/cache/erlang")
local otp_root = "/home/u/.version-fox/cache/erlang/v-26.2.3/erlang-26.2.3"
commands["command -v erlc 2>/dev/null"] = {}
commands[cache_find] = {
    otp_root .. "/bin/erlc",
    otp_root .. "/bootstrap/bin/erlc",
    otp_root .. "/release/bin/erlc",
}
check(
    elixir_utils.find_erlang_bin("/home/u/.version-fox/cache"),
    otp_root .. "/release/bin",
    "release/bin of a source build"
)

-- Without release/bin, a prebuilt install's bin is used, and a bootstrap alone is not.
commands[cache_find] = {
    "/home/u/.version-fox/cache/erlang/v-25.3.2/erlang-25.3.2/bootstrap/bin/erlc",
    "/home/u/.version-fox/cache/erlang/v-25.3.2/erlang-25.3.2/bin/erlc",
}
check(
    elixir_utils.find_erlang_bin("/home/u/.version-fox/cache"),
    "/home/u/.version-fox/cache/erlang/v-25.3.2/erlang-25.3.2/bin",
    "bin of a prebuilt install"
)

-- The prebuilt Erlang/OTP of issue #23 is named OTP-28.4.2 by vfox-erlang, and
-- its Install script keeps erlc in bin/ at the root of the install.
local prebuilt = "/home/u/.version-fox/cache/erlang/v-OTP-28.4.2/erlang-OTP-28.4.2"
commands[cache_find] = { prebuilt .. "/bin/erlc" }
check(elixir_utils.find_erlang_bin("/home/u/.version-fox/cache"), prebuilt .. "/bin", "OTP-28.4.2 prebuilt")

-- Where the cache holds only a bootstrap, mise's installs are searched.
local mise_find = find_in("/home/u/.local/share/mise/installs/erlang")
commands[cache_find] = { otp_root .. "/bootstrap/bin/erlc" }
commands[mise_find] = { "/home/u/.local/share/mise/installs/erlang/26.2.3/bin/erlc" }
check(
    elixir_utils.find_erlang_bin("/home/u/.version-fox/cache"),
    "/home/u/.local/share/mise/installs/erlang/26.2.3/bin",
    "in mise"
)

-- Both mise backends use the same installs directory as link --detect.
local getenv = os.getenv
local env = { HOME = "/home/u", XDG_DATA_HOME = "~/data" }
os.getenv = function(name)
    return env[name]
end
local xdg = "/home/u/data/mise/installs/erlang"
commands[find_in(xdg)] = { xdg .. "/26.2.3/bin/erlc" }
check(elixir_utils.find_erlang_bin(nil), xdg .. "/26.2.3/bin", "mise compiler under XDG_DATA_HOME")
env.MISE_DATA_DIR = "~/other"
env.MISE_INSTALLS_DIR = "~/tools"
local tools = "/home/u/tools/vfox-version-fox-vfox-erlang"
commands[find_in(tools)] = { tools .. "/26.2.3/release/bin/erlc" }
check(elixir_utils.find_erlang_bin(nil), tools .. "/26.2.3/release/bin", "MISE_INSTALLS_DIR wins for the vfox backend")
os.getenv = getenv

commands[mise_find] = {}
local custom_root = "/var/cache/sdks"
local custom_find = find_in("/var/cache/sdks/erlang")
commands[custom_find] = { custom_root .. "/erlang/v-26.2.3/erlang-26.2.3/release/bin/erlc" }
commands[find_in("/var/cache/erlang")] = { "/var/cache/erlang/v-30.0/erlang-30.0/bin/erlc" }
check(
    elixir_utils.find_erlang_bin(custom_root),
    custom_root .. "/erlang/v-26.2.3/erlang-26.2.3/release/bin",
    "same SDK root wins"
)
commands[custom_find] = {}
check(elixir_utils.find_erlang_bin(custom_root), nil, "do not use unrelated ancestor Erlang")
check(elixir_utils.find_erlang_bin("/home/u/.version-fox/cache"), nil, "not found")

-- An alias changes the SDK directory, but not the name of the inner install.
local alias_root = elixir_utils.install_root(custom_root .. "/ex/v-1.16.2/elixir-1.16.2")
commands[custom_find] = { custom_root .. "/erlang/v-26.2.3/erlang-26.2.3/bin/erlc" }
check(
    elixir_utils.find_erlang_bin(alias_root),
    custom_root .. "/erlang/v-26.2.3/erlang-26.2.3/bin",
    "an alias still finds sibling Erlang"
)
commands[custom_find] = {}
check(elixir_utils.find_erlang_bin(alias_root), nil, "alias ignores an unrelated ancestor cache")

local function erlc(version, layout)
    return string.format("%s/erlang/v-%s/erlang-%s/%s/erlc", custom_root, version, version, layout or "release/bin")
end
local function expect_compiler(elixir, paths, expected)
    commands[custom_find] = paths
    check(elixir_utils.find_erlang_bin(custom_root, elixir), expected:match("^(.*)/erlc$"), "compiler for " .. elixir)
end

-- Version and compatibility come before layout. Compare all numeric parts,
-- even after the third, and use the preferred layout only to break ties.
expect_compiler("1.17.3", { erlc("27.3.4.17"), erlc("27.3") }, erlc("27.3.4.17"))
expect_compiler("1.19.5", { erlc("28.5"), erlc("28.5.0.7") }, erlc("28.5.0.7"))
expect_compiler("1.16.2", { erlc("26.2.5.21"), erlc("29.0.6") }, erlc("26.2.5.21"))
expect_compiler("1.16.2", { erlc("26.2.9"), erlc("OTP-26.2.10", "bin") }, erlc("OTP-26.2.10", "bin"))
expect_compiler("1.16.2", { erlc("26.0-rc2"), erlc("26.0-rc3") }, erlc("26.0-rc3"))
expect_compiler("1.16.2", { erlc("26.0-rc3"), erlc("26.0", "bin") }, erlc("26.0", "bin"))
expect_compiler("1.16.2", { erlc("26.2.3", "bin"), erlc("26.2.3", "lib/erlang/bin") }, erlc("26.2.3", "bin"))
expect_compiler("1.16.2", { erlc("custom"), erlc("24.0"), erlc("23.3") }, erlc("24.0"))
expect_compiler("1.14.4", { erlc("25.3"), erlc("26.0") }, erlc("25.3"))
expect_compiler("1.14.5", { erlc("25.3"), erlc("26.0") }, erlc("26.0"))
expect_compiler("1.21.0-rc.0", { erlc("30.0"), erlc("29.0") }, erlc("29.0"))
expect_compiler("1.20-latest", { erlc("30.0"), erlc("29.0") }, erlc("29.0"))
expect_compiler("2.0.0", { erlc("30.2"), erlc("30.11") }, erlc("30.11"))

-- A known compatible version in mise wins over an unsupported one in vfox.
local mise_vfox = find_in("/home/u/.local/share/mise/installs/vfox-version-fox-vfox-erlang")
local mise_otp = "/home/u/.local/share/mise/installs/vfox-version-fox-vfox-erlang/26.2.3/release/bin/erlc"
commands[mise_vfox] = { mise_otp }
commands[mise_find] = { "/home/u/.local/share/mise/installs/erlang/25.3/bin/erlc" }
expect_compiler("1.16.2", { erlc("29.0.6"), erlc("custom") }, mise_otp)
expect_compiler("1.16.2", { erlc("24.1") }, erlc("24.1"))
commands["command -v erlc 2>/dev/null"] = { "/chosen/bin/erlc" }
expect_compiler("1.16.2", { erlc("26.2.3") }, "/chosen/bin/erlc")
commands["command -v erlc 2>/dev/null"] = {}
commands[mise_find] = {}
commands[mise_vfox] = {}
commands[custom_find] = { erlc("23.1"), erlc("29.0.6"), erlc("29.0-rc3") }
local compatible, why = pcall(function()
    elixir_utils.require_erlang_bin(custom_root, "1.16.2")
end)
assert(not compatible and tostring(why):find("1.16.2 requires Erlang/OTP 24 to 26", 1, true), tostring(why))
assert(tostring(why):find("23.1", 1, true) and tostring(why):find("29.0.6", 1, true), tostring(why))
assert(tostring(why):find("29.0-rc3", 1, true), "incompatible release candidate: " .. tostring(why))

-- Without Erlang/OTP the error says what to install.
local ok, err = pcall(function()
    elixir_utils.require_erlang_bin("/home/u/.version-fox/cache")
end)
assert(not ok and tostring(err):find("vfox install erlang@26.2.3", 1, true), "missing erlang: " .. tostring(err))

-- The Erlang/OTP release a hex.pm name names, and the names latest is refused for.
check(elixir_utils.hex_otp_release("1.16.2-otp-26"), "26", "release with OTP")
check(elixir_utils.hex_otp_release("main-otp-26"), "26", "branch with OTP")
check(elixir_utils.hex_otp_release("1.20.5"), nil, "no OTP suffix")
check(elixir_utils.check_hex_build("1.16.2-otp-26"), "26", "named build")
check(elixir_utils.check_hex_build("1.20.5"), nil, "unnamed build")
ok, err = pcall(function()
    elixir_utils.check_hex_build("1.20-latest")
end)
assert(not ok and tostring(err):find("has no pre-built build on hex.pm", 1, true), "latest: " .. tostring(err))

-- A source directory with a space or another character the shell reads is refused,
-- because Elixir's Makefile expands it without quotes (issue #31). A plain path is not.
for _, path in ipairs({ "/home/u/vfox home/cache", "/home/u/it's/cache", "/home/u/cost$5", "/home/u/a(b)" }) do
    ok, err = pcall(function()
        elixir_utils.check_build_path(path)
    end)
    assert(
        not ok and tostring(err):find("cannot run in", 1, true) and tostring(err):find("storage.sdkPath", 1, true),
        "refuse " .. path .. ": " .. tostring(err)
    )
end
ok, err = pcall(function()
    elixir_utils.check_build_path("/home/u/.version-fox/cache/elixir/v-1.16.2/elixir-1.16.2")
end)
assert(ok, "a plain path is refused: " .. tostring(err))
