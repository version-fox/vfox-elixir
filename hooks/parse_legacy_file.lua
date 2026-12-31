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

local installed_version = require("installed_version")
local platform = require("platform")

-- PowerShell can write a UTF-8 BOM or UTF-16. Version names use only ASCII:
-- a non-ASCII code unit must never turn into a digit or a line break.
local function read_version(path)
    local file = io.open(path, "rb")
    if not file then
        return nil
    end
    -- This file comes from the project and can be read at every shell prompt.
    local text = file:read(4097) or ""
    file:close()
    if #text > 4096 then
        return nil
    end
    local bom = text:sub(1, 2)
    if bom == "\255\254" or bom == "\254\255" then
        if #text % 2 ~= 0 then
            return nil
        end
        text = text:sub(3):gsub("(.)(.)", function(a, b)
            local low = bom == "\255\254" and a or b
            local high = bom == "\255\254" and b or a
            return high == "\000" and low:byte() < 128 and low or "?"
        end)
    else
        text = text:gsub("^\239\187\191", "")
    end
    local line = text:match("^%s*([^\r\n]+)")
    return line and platform.trim(line)
end

-- For a short request such as 1 or 1.18, compare stable releases numerically.
-- Leave the choice of OTP build for that release to installed_version.find.
local function newest(names, prefix)
    local best, minor, patch
    for name in pairs(names) do
        local release = name:gsub("%-elixir%-otp%-%d+$", ""):gsub("%-otp%-%d+$", "")
        if release:sub(1, #prefix + 1) == prefix .. "." then
            local m, p = release:match("^%d+%.(%d+)%.(%d+)$")
            m, p = tonumber(m), tonumber(p)
            if m and (not best or m > minor or (m == minor and p > patch)) then
                best, minor, patch = release, m, p
            end
        end
    end
    return best
end

function PLUGIN:ParseLegacyFile(ctx)
    local request = read_version(ctx.filepath)
    if not request or request == "" then
        return {}
    end
    local installed = {}
    local files = package.loaded.file
    if ctx.strategy == nil and files then
        -- mise 2026.12.22 implements getInstalledVersions with Available. Use
        -- its local file API instead, scoped to this plugin's tool name.
        local base = platform.mise_installs_dir()
        if not base then
            return {}
        end
        local ok, dirs = pcall(files.list, platform.join(base, platform.basename(RUNTIME.pluginDirPath)))
        if not ok then
            return {}
        end
        local launcher = platform.is_windows() and "elixir.bat" or "elixir"
        for _, dir in ipairs(dirs) do
            -- stat does not follow moving aliases like 1.18 and latest.
            local found, entry = pcall(files.stat, dir)
            if found and entry and entry.is_dir then
                local readable, bin = pcall(files.stat, platform.child(dir, "bin", launcher))
                if readable and bin and bin.is_file then
                    installed[platform.basename(dir)] = true
                end
            end
        end
    else
        for _, name in ipairs(ctx.getInstalledVersions()) do
            installed[name] = true
        end
    end
    if request:match("^%d+$") or request:match("^%d+%.%d+$") then
        if ctx.strategy == "latest_installed" then
            request = newest(installed, request)
        elseif ctx.strategy == "latest_available" then
            local ok, releases = pcall(self.Available, self, {})
            if not ok then
                return {}
            end
            local available = {}
            for _, release in ipairs(releases) do
                available[release.version] = true
            end
            request = newest(available, request)
        end
    end
    return { version = request and installed_version.find(installed, request) }
end
