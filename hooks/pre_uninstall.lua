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

local platform = require("platform")
local utils = require("elixir_utils")

-- vfox skips linked versions. Only the official Windows installer leaves a
-- local uninstaller; named copies need the same cleanup as normal installs.
function PLUGIN:PreUninstall(ctx)
    if not platform.is_windows() then
        return
    end
    local sdk = ctx.main.path
    if not utils.install_root(sdk) or not platform.file_exists(platform.join(sdk, "Uninstall.exe")) then
        return
    end
    local script = platform.child(RUNTIME.pluginDirPath, "lib", "uninstall.ps1")
    -- Allow the bundled local script on Windows clients for this process only.
    -- Group Policy still takes precedence. Older installs can contain ! and %.
    local cmd = [[""%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive ]]
        .. [[-ExecutionPolicy RemoteSigned -Command "$ErrorActionPreference = 'Stop'; & ]]
        .. platform.powershell_path(script)
        .. " -Sdk "
        .. platform.powershell_path(sdk)
        .. '""'
    if os.execute(cmd) ~= 0 then
        error("Could not clean up the Elixir Windows installer. Check the error above and retry.", 0)
    end
end
