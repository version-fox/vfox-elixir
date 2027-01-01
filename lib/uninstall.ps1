# Copyright 2026 vfox-elixir contributors
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#   http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

param([Parameter(Mandatory)][string]$Sdk)
$ErrorActionPreference = 'Stop'
# NSIS records the absolute path vfox supplied, including 8.3 components.
# GetFullPath would expand those names and miss the registry entries.
$exe = [IO.Path]::Combine($Sdk, 'Uninstall.exe')
foreach ($path in @([IO.Path]::GetDirectoryName($Sdk), $Sdk, $exe)) {
    try { $attributes = [IO.File]::GetAttributes($path) }
    catch [IO.FileNotFoundException], [IO.DirectoryNotFoundException] { return }
    if ($attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Refusing to clean up through a reparse point: $path"
    }
}
# A read lock or access denial must stop removal before any registration changes.
[IO.File]::OpenRead($exe).Dispose()

# The 32-bit NSIS installer shares these two keys across all Elixir releases.
# Never run a command read from the registry, even if it starts with our path.
$machine = [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine', 'Registry32')
$app = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\Elixir'
$install = 'Software\Elixir\Elixir'
function Get-Registration($path, $name) {
    $key = $machine.OpenSubKey($path)
    if ($key) {
        try {
            $value = $key.GetValue($name, '', 'DoNotExpandEnvironmentNames')
            if ($value -is [string]) { return $value }
        }
        finally { $key.Close() }
    }
}

$commands = @($exe, ('"' + $exe + '"'))
if ((Get-Registration $app 'UninstallString') -in $commands -and
    (Get-Registration $install 'InstallRoot') -eq $Sdk) {
    # _?= keeps NSIS in this process instead of forking a temporary copy.
    # It must come last, unquoted even for a path containing spaces.
    $process = Start-Process -FilePath $exe -ArgumentList "/S _?=$Sdk" -Wait -PassThru
    if ($process.ExitCode -ne 0) { throw "Elixir uninstaller failed: $($process.ExitCode)" }
}

# For a partial or mixed registration NSIS would remove the other copy too.
# Recheck each exact value before removing a leftover key, never its siblings.
if ((Get-Registration $app 'UninstallString') -in $commands) { $machine.DeleteSubKey($app) }
if ((Get-Registration $install 'InstallRoot') -eq $Sdk) { $machine.DeleteSubKey($install) }
