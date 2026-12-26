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

--- Select a compiler for a source build when the caller has not chosen one on PATH.
local platform = require("platform")
local otp = {}

-- Elixir 1.x minor -> minimum, maximum, optional first patch supporting one more OTP.
-- https://hexdocs.pm/elixir/compatibility-and-deprecations.html#between-elixir-and-erlang-otp
-- 1.21 is listed in the same table in the source of v1.21.0-rc.0.
local supported = {
    [0] = { 17, 17, 5 },
    [1] = { 17, 18 },
    [2] = { 18, 18, 6 },
    [3] = { 18, 19 },
    [4] = { 18, 19, 5 },
    [5] = { 18, 20 },
    [6] = { 19, 20, 6 },
    [7] = { 19, 22 },
    [8] = { 20, 22 },
    [9] = { 20, 22 },
    [10] = { 21, 22, 3 },
    [11] = { 21, 23, 4 },
    [12] = { 22, 24 },
    [13] = { 22, 24, 4 },
    [14] = { 23, 25, 5 },
    [15] = { 24, 26 },
    [16] = { 24, 26 },
    [17] = { 25, 27 },
    [18] = { 25, 27 },
    [19] = { 26, 28 },
    [20] = { 27, 29 },
    [21] = { 27, 29 },
}

local function range(elixir)
    local minor, patch = elixir:match("^1%.(%d+)%.(%d+)")
    minor = minor or elixir:match("^1%.(%d+)%-latest$")
    local row = supported[tonumber(minor)]
    if row then
        local extra = row[3] and patch and tonumber(patch) >= row[3]
        return row[1], row[2] + (extra and 1 or 0)
    end
end

-- Match the entire layout below the install, so a bootstrap/bin/erlc or an
-- internal erts-*/bin/erlc cannot win by sharing a suffix with a real compiler.
local layouts = { ["release/bin/erlc"] = 1, ["bin/erlc"] = 2, ["lib/erlang/bin/erlc"] = 3 }

local function candidate(root, path)
    local relative = path:sub(#root + 2)
    local name, layout = relative:match("^v%-([^/]+)/erlang%-%1/(.+)$")
    if not name then
        name, layout = relative:match("^([^/]+)/(.+)$") -- mise
    end
    if not layouts[layout] then
        return nil
    end
    local version = name:gsub("^OTP%-", "")
    local numeric, rc = version:match("^(%d[%d.]*)%-rc(%d+)$")
    numeric = numeric or version
    local parts = {}
    if numeric:match("^%d[%d.]*$") and not numeric:find("..", 1, true) and not numeric:match("%.$") then
        for part in numeric:gmatch("%d+") do
            table.insert(parts, tonumber(part))
        end
    end
    return { path = path, version = version, parts = parts, rc = tonumber(rc), layout = layouts[layout] }
end

local function better(a, b)
    if not b then
        return true
    end
    for i = 1, math.max(#a.parts, #b.parts) do
        local left, right = a.parts[i] or 0, b.parts[i] or 0
        if left ~= right then
            return left > right
        end
    end
    if a.rc ~= b.rc then
        return (a.rc or math.huge) > (b.rc or math.huge)
    end
    if a.layout ~= b.layout then
        return a.layout < b.layout
    end
    return a.path < b.path
end

--- Search groups in order (vfox, then mise). A directory with an unknown
--- version is a last resort, after all known compatible versions.
function otp.select(groups, elixir)
    local min, max = range(elixir or "")
    local rejected, fallback = {}, nil
    for _, roots in ipairs(groups) do
        local best
        for _, root in ipairs(roots) do
            local command = "find "
                .. platform.shell_quote(root)
                .. [[ -maxdepth 6 -name erlc -exec test -f {} \; -exec test -x {} \; -print 2>/dev/null]]
            for _, path in ipairs(platform.lines(command)) do
                local item = candidate(root, path)
                if item then
                    local major = item.parts[1]
                    if not major then
                        fallback = fallback or item
                    elseif min and (major < min or major > max) then
                        rejected[item.version] = true
                    elseif better(item, best) then
                        best = item
                    end
                end
            end
        end
        if best then
            if elixir and not min then
                print("Warning: no known Erlang/OTP range for Elixir " .. elixir .. ".")
            end
            return platform.dirname(best.path)
        end
    end
    if fallback then
        print("Warning: could not determine the Erlang/OTP version of " .. fallback.path)
        return platform.dirname(fallback.path)
    end
    if next(rejected) then
        local names = {}
        for name in pairs(rejected) do
            table.insert(names, name)
        end
        table.sort(names)
        local message = "Elixir %s requires Erlang/OTP %d to %d. Found %s."
        return nil, string.format(message, elixir, min, max, table.concat(names, ", "))
    end
    return nil
end

return otp
