[中文](zh-CN/platforms.md) | [English](platforms.md)

# Platforms

The plugin runs on Linux, macOS and Windows. Each platform installs Elixir in its own way:

| Platform | Install method | Hex prebuilt (`VFOX_ELIXIR_MIRROR=hex`) |
| --- | --- | --- |
| Linux | source build with `make` | supported |
| macOS | source build with `make` | supported |
| Windows | official installer `.exe`, silent install | not supported, the install stops with an error |

| | Source (Linux, macOS) | Hex prebuilt (Linux, macOS) | Official installer (Windows) |
| --- | --- | --- | --- |
| Example name | `1.16.2` | `1.16.2-otp-26` | `1.16.2-elixir-otp-26` |
| Downloaded from | GitHub, `archive/refs/tags/v<version>.tar.gz` | builds.hex.pm, `<ref>.zip` | GitHub release `v<version>`, `elixir-otp-<N>.exe` |
| Build step | `make` | none | none, the installer runs silently |
| `erlc` needed to install | yes, see [erlang.md](erlang.md) | no | no |
| Erlang/OTP needed to run | yes | yes, the OTP major version must match `-otp-<N>` | yes, `erl` must be on `PATH` |
| Names listed by `vfox search` | `assets/versions.txt` | builds.txt | `assets/versions_win.txt` |

## Linux

You need:

- `make`. On Ubuntu and Debian it comes with `build-essential`.
- Erlang/OTP with `erl` and `erlc`, see [erlang.md](erlang.md).
- Access to github.com for the source archive.

```bash
vfox add erlang
vfox install erlang@26.2.3
vfox use -g erlang@26.2.3
vfox add elixir
vfox install elixir@1.16.2
vfox use -g elixir@1.16.2
```

`vfox use -g` takes effect in shells that load vfox, see `vfox activate` in the vfox documentation.

## macOS

You need `make`, which comes with the Xcode Command Line Tools (`xcode-select --install`), and Erlang/OTP. The commands are the same as on Linux. The build dependencies of Erlang/OTP are in [erlang.md](erlang.md).

This page was not tested on a Mac. macOS installs are covered by the E2E tests, see [e2e.md](e2e.md).

## Windows

You need:

- vfox 0.5.3 or later. `vfox link --detect` needs vfox 1.1.0 or later.
- Access to github.com for the installer and its `.exe.sha256sum` file.
- Windows PowerShell. The plugin uses .NET to check the installer's SHA-256 before running it. If the published checksum is missing, invalid or different from the file hash, the install stops.
- Erlang/OTP, installed separately, see [erlang.md](erlang.md).

```powershell
vfox add erlang
vfox install erlang@26.2.3
vfox use -g erlang@26.2.3
vfox add elixir
vfox install elixir@1.16.2-elixir-otp-26
vfox use -g elixir@1.16.2-elixir-otp-26
```

What to know:

- The installer does not need Erlang/OTP to finish, but `elixir.bat` runs `erl`. Select Erlang/OTP with `vfox use -g` so that `erl` is on `PATH`.
- Version names are `<version>-elixir-otp-<N>`. Use `vfox search elixir` to see them. The list starts at `1.15.0-rc.2`. For older versions, the deprecated [Online Elixir Installer](https://github.com/elixir-lang/elixir-windows-setup/releases/tag/v2.4) is still available.
- The installer does not change `PATH`. The plugin adds `<path>\bin` through vfox's environment.
- Hex prebuilt packages are not available. `VFOX_ELIXIR_MIRROR=hex` and `vfox search elixir hex` are refused, see [mirror.md](mirror.md).

Windows paths can include spaces and parentheses, as in `C:\tools (x86)`. Keep control characters and `" % !` out of the plugin directory (`VFOX_HOME`) and the SDK path. The installer requires an unquoted `/D=` argument, so the SDK path must also avoid `^ & | < >`. If you see the `cmd.exe metacharacter` error, check `VFOX_HOME` and `storage.sdkPath` before retrying.

This page was not tested on Windows. The Windows install path is covered by the E2E tests, see [e2e.md](e2e.md).

### Uninstalling on Windows

The official installer shares two registry keys across Elixir versions. When both point to the version you remove through this plugin with vfox or mise, the plugin runs that copy's `Uninstall.exe` silently and waits for it to finish. If the entries point to different installations, the plugin removes only the entries that match this copy. It never runs a command from the registry.

For a version added with `vfox link` or `mise link`, uninstall removes only the link. The plugin does not run the external installation's uninstaller or change its registry entries.

For a managed installation, a missing `Uninstall.exe` means there is no installer to run. If the file is unreadable, or the SDK, its parent or the uninstaller is a symbolic link or junction, normal removal stops before changing the registry or deleting the SDK.

The plugin runs the local cleanup script with `RemoteSigned` for that Windows PowerShell process only. It does not change your saved execution policy. Group Policy still applies.

If cleanup fails, check the error and retry with the permissions used to install. Hex packages do not use the Windows installer.

#### Skip cleanup for one installation

If Windows still blocks cleanup, you can ask to remove the SDK directory **including its uninstaller** without running the cleanup script. Windows may keep registry entries that point to the deleted files. Do not delete shared registry keys by hand.

**Native vfox option.** If `vfox uninstall --help` lists `--skip-installer-cleanup` ([vfox 1.1.2+](https://github.com/version-fox/vfox/pull/1362)), use one exact installed name from `vfox list elixir`, including the OTP suffix:

```powershell
vfox uninstall --skip-installer-cleanup elixir@1.16.2-elixir-otp-26
```

vfox warns you about the target directory and removes it **without a confirmation prompt**. An exact copy name such as `elixir@workcopy` from `install --as workcopy` works. Version aliases, prefixes, `latest` and linked versions do not. On these builds the plugin ignores `VFOX_ASK_SKIP_WINDOWS_CLEANUP`. Without the flag, cleanup runs normally and a failure still stops removal.

**Older vfox and mise.** The console prompt requires vfox-elixir 1.0.10 or later. Earlier plugins can ignore the variable and uninstall normally. Use the exact `name@version` in both places, including the OTP suffix. With `vfox add --alias ex` and `vfox install --as workcopy`, use `ex@workcopy`. Under mise the variable uses `elixir@<version>` even if the tool has a different name.

Run one target at a time in a child process so the request expires with the command:

```bat
cmd.exe /d /c "set VFOX_ASK_SKIP_WINDOWS_CLEANUP=elixir@1.16.2-elixir-otp-26&&vfox uninstall elixir@1.16.2-elixir-otp-26"
```

Check the target and directory shown in the console. Press uppercase `S` within 20 seconds to skip cleanup, or `N` to cancel. A timeout, a mismatched name, CI or no console cancels the uninstall. Piping `S` cannot confirm it. If vfox cannot remove the directory, it still reports the error. A retry needs fresh confirmation.

## Erlang/OTP

Elixir needs Erlang/OTP on every platform. See [erlang.md](erlang.md) for the versions to pick and how the plugin finds it.
