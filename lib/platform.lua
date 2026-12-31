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

--- Small helpers for paths, shell commands and files that depend on the
--- platform vfox runs on. Shared by lib/elixir_utils.lua and lib/detect_elixir.lua.
local platform = {}

--- Returns true when vfox runs the plugin on Windows.
function platform.is_windows()
    return RUNTIME ~= nil and RUNTIME.osType == "windows"
end

--- Returns the path separator of the platform: `\` on Windows, `/` elsewhere.
function platform.separator()
    if platform.is_windows() then
        return "\\"
    end
    return "/"
end

--- Joins two path segments with the platform separator. An empty left side
--- stays empty, so a missing environment variable never yields a rooted path.
function platform.join(left, right)
    if left == nil or left == "" then
        return ""
    end
    local last = left:sub(-1)
    if last == "/" or last == "\\" then
        return left .. right
    end
    return left .. platform.separator() .. right
end

--- Joins a base directory and the segments below it with the platform
--- separator. A segment may hold several names separated by "/" or "\", such
--- as "lib/elixir", so the result never mixes separators.
function platform.child(base, ...)
    local path = base
    for _, segment in ipairs({ ... }) do
        for part in segment:gmatch("[^/\\]+") do
            path = platform.join(path, part)
        end
    end
    return path
end

--- Returns the parent directory of a path, or nil when it has none.
function platform.dirname(path)
    local parent = path:match("^(.*)[/\\][^/\\]+$")
    if parent == nil or parent == "" then
        return nil
    end
    return parent
end

--- Returns the last segment of a path.
function platform.basename(path)
    return path:match("([^/\\]+)$") or path
end

--- Returns text without leading and trailing whitespace.
function platform.trim(value)
    return (value:gsub("^%s+", ""):gsub("%s+$", ""))
end

--- Returns the value of an environment variable, or nil when it is unset or empty.
function platform.env(name)
    local value = os.getenv(name)
    if value == nil or value == "" then
        return nil
    end
    return value
end

--- Like mise's var_path, expand only a leading ~ path component, never shell syntax.
local function mise_path(name)
    local value = platform.env(name)
    local windows = platform.is_windows()
    if not value or (value ~= "~" and not value:match(windows and "^~[/\\]" or "^~/")) then
        return value
    end

    -- Only an absolute MISE_TILDE_HOME overrides the user's home. mise folds
    -- .. in that override, but keeps it in the path following the tilde.
    local override = platform.env("MISE_TILDE_HOME") or ""
    local base
    if windows then
        override = override:gsub("/", "\\")
        base = override:match("^%a:\\") or override:match("^\\\\[^\\]+\\[^\\]+")
    else
        base = override:match("^/")
    end
    local component = windows and "[^/\\]+" or "[^/]+"
    local parts = {}
    if base then
        for part in override:sub(#base + 1):gmatch(component) do
            if part == ".." then
                parts[#parts] = nil
            elseif part ~= "." then
                table.insert(parts, part)
            end
        end
    else
        base = platform.env(windows and "USERPROFILE" or "HOME")
    end
    for part in value:sub(2):gmatch(component) do
        if part ~= "." then
            table.insert(parts, part)
        end
    end
    if not base or #parts == 0 then
        return base
    end
    return platform.join(base, table.concat(parts, platform.separator()))
end

--- The parent of mise's per-tool directories, or nil without a usable base.
--- The default data directory uses the real home, not MISE_TILDE_HOME.
function platform.mise_installs_dir()
    local installs = mise_path("MISE_INSTALLS_DIR")
    if installs then
        return installs
    end
    local data = mise_path("MISE_DATA_DIR")
    if data then
        return platform.join(data, "installs")
    end
    local data_home = mise_path("XDG_DATA_HOME")
    if platform.is_windows() then
        local profile = platform.env("USERPROFILE")
        data_home = data_home or mise_path("LOCALAPPDATA") or (profile and platform.child(profile, "AppData", "Local"))
    else
        local home = platform.env("HOME")
        data_home = data_home or (home and platform.child(home, ".local", "share"))
    end
    return data_home and platform.child(data_home, "mise", "installs")
end

--- Quotes a value for the shell that os.execute uses: cmd.exe on Windows, sh elsewhere.
function platform.shell_quote(value)
    if platform.is_windows() then
        return '"' .. value:gsub('"', '""') .. '"'
    end
    return "'" .. value:gsub("'", "'\\''") .. "'"
end

--- cmd.exe can expand variables inside quotes. Rebuild a path from its UTF-8
--- bytes in PowerShell so neither shell interprets characters in the path.
function platform.powershell_path(path)
    local bytes = {}
    for i = 1, #path do
        bytes[i] = path:byte(i)
    end
    return "([Text.Encoding]::UTF8.GetString([byte[]](" .. table.concat(bytes, ",") .. ")))"
end

--- Returns every line of a shell command's output, without surrounding
--- whitespace and without blank lines. Returns {} when the command cannot run.
--- The lines are read one at a time with read("*l"), not with lines(): on Windows
--- vfox 1.1.0 replaces io.popen with a handle that has read, write and close, and
--- no lines method.
function platform.lines(command)
    if io.popen == nil then
        return {}
    end
    local handle = io.popen(command, "r")
    if not handle then
        return {}
    end
    local result = {}
    while true do
        local line = handle:read("*l")
        if line == nil then
            break
        end
        line = platform.trim(line)
        if line ~= "" then
            table.insert(result, line)
        end
    end
    handle:close()
    return result
end

--- Returns the first line of a shell command's output, or nil.
function platform.first_line(command)
    return platform.lines(command)[1]
end

--- Lists the immediate children of a directory as full paths, or {}.
--- On Windows, optionally return the first target of each directory link
--- or junction as well. Files appear too on Unix; callers check what they expect.
function platform.list_children(dir, with_targets)
    if dir == nil or dir == "" then
        return {}
    end
    local command
    if platform.is_windows() then
        -- cmd.exe expands variables even inside double quotes.
        if dir:find('[%c"%%!]') then
            return {}
        end
        if with_targets then
            -- Read each name and its first target together, in the same encoding.
            -- Keep the directory out of the PowerShell source. A Windows file
            -- name cannot contain the delimiter |.
            local script = "[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false); "
                .. "Get-ChildItem -LiteralPath $env:VFOX_ELIXIR_DIR -Force -Directory "
                .. "| ForEach-Object { $_.Name + '|' + ($_.Target -join '') }"
            command = "set "
                .. platform.shell_quote("VFOX_ELIXIR_DIR=" .. dir)
                .. [[ && "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -Command ]]
                .. platform.shell_quote(script)
                .. " 2>nul"
        else
            command = "dir /b /ad " .. platform.shell_quote(dir) .. " 2>nul"
        end
    else
        command = "ls -1 " .. platform.shell_quote(dir) .. " 2>/dev/null"
    end
    local result, targets = {}, {}
    for _, line in ipairs(platform.lines(command)) do
        local name, target = line, nil
        if platform.is_windows() and with_targets then
            name, target = line:match("^([^|]+)|(.*)$")
        end
        if name and name ~= "." and name ~= ".." then
            local path = platform.join(dir, name)
            table.insert(result, path)
            if target and target ~= "" then
                targets[path] = target
            end
        end
    end
    return result, targets
end

--- Returns true when the path can be opened for reading. A directory counts
--- as well on Unix, so callers that need a file read it as well.
function platform.file_exists(path)
    local file = io.open(path, "r")
    if file == nil then
        return false
    end
    file:close()
    return true
end

--- Returns true when path is a regular file that the current user can run. On
--- Windows there is no execute bit, so a file that exists counts. On Unix the
--- shell tests the bit, because a launcher that has lost it cannot be run.
function platform.is_executable(path)
    if not platform.file_exists(path) then
        return false
    end
    if platform.is_windows() then
        return true
    end
    local quoted = platform.shell_quote(path)
    return platform.first_line("test -f " .. quoted .. " && test -x " .. quoted .. " && echo yes") == "yes"
end

--- Returns the content of a file, or nil when it cannot be read.
function platform.read_file(path)
    local file = io.open(path, "r")
    if file == nil then
        return nil
    end
    local content = file:read("*a")
    file:close()
    return content
end

return platform
