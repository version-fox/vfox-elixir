[中文](platforms.md) | [English](../platforms.md)

# 平台

插件可以在 Linux、macOS 和 Windows 上运行。每个平台的安装方式不同：

| 平台 | 安装方式 | Hex 预编译包（`VFOX_ELIXIR_MIRROR=hex`） |
| --- | --- | --- |
| Linux | 用 `make` 从源码构建 | 支持 |
| macOS | 用 `make` 从源码构建 | 支持 |
| Windows | 官方安装器 `.exe`，静默安装 | 不支持，安装会直接报错 |

| | 源码（Linux、macOS） | Hex 预编译包（Linux、macOS） | 官方安装器（Windows） |
| --- | --- | --- | --- |
| 版本名示例 | `1.16.2` | `1.16.2-otp-26` | `1.16.2-elixir-otp-26` |
| 下载来源 | GitHub，`archive/refs/tags/v<版本>.tar.gz` | builds.hex.pm，`<ref>.zip` | GitHub 发行版 `v<版本>`，`elixir-otp-<N>.exe` |
| 构建步骤 | `make` | 无 | 无，安装器静默运行 |
| 安装时需要 `erlc` | 需要，见 [erlang.md](erlang.md) | 不需要 | 不需要 |
| 运行时需要 Erlang/OTP | 需要 | 需要，OTP 主版本必须与 `-otp-<N>` 一致 | 需要，`erl` 必须在 `PATH` 上 |
| `vfox search` 列出的来源 | `assets/versions.txt` | builds.txt | `assets/versions_win.txt` |

## Linux

需要：

- `make`。Ubuntu 和 Debian 上它包含在 `build-essential` 中。
- 带有 `erl` 和 `erlc` 的 Erlang/OTP，见 [erlang.md](erlang.md)。
- 能访问 github.com，以下载源码包。

```bash
vfox add erlang
vfox install erlang@26.2.3
vfox use -g erlang@26.2.3
vfox add elixir
vfox install elixir@1.16.2
vfox use -g elixir@1.16.2
```

`vfox use -g` 对已挂载 vfox 的 Shell 生效，挂载方法见 vfox 文档中的 `vfox activate`。

## macOS

需要 `make`（由 Xcode Command Line Tools 提供，运行 `xcode-select --install` 安装）和 Erlang/OTP。命令与 Linux 相同。Erlang/OTP 的构建依赖见 [erlang.md](erlang.md)。

本页没有在 Mac 上实际测试。macOS 上的安装由 E2E 测试覆盖，见 [e2e.md](e2e.md)。

## Windows

需要：

- vfox 0.5.3 或更高版本。`vfox link --detect` 需要 vfox 1.1.0 或更高版本。
- 能访问 github.com，下载安装器及其 `.exe.sha256sum` 文件。
- Windows PowerShell。插件会在运行安装器前通过 .NET 校验 SHA-256。如果官方校验和缺失、格式有误或与文件不符，安装会停止。
- 单独安装的 Erlang/OTP，见 [erlang.md](erlang.md)。

```powershell
vfox add erlang
vfox install erlang@26.2.3
vfox use -g erlang@26.2.3
vfox add elixir
vfox install elixir@1.16.2-elixir-otp-26
vfox use -g elixir@1.16.2-elixir-otp-26
```

注意事项：

- 安装器不需要 Erlang/OTP 也能完成，但 `elixir.bat` 会调用 `erl`。使用 Elixir 之前，请用 `vfox use -g` 选择 Erlang/OTP，让 `erl` 在 `PATH` 上。
- 版本名为 `<版本>-elixir-otp-<N>`，用 `vfox search elixir` 查看。列表从 `1.15.0-rc.2` 开始。更早的版本可以使用已弃用的 [Online Elixir Installer](https://github.com/elixir-lang/elixir-windows-setup/releases/tag/v2.4)。
- 安装器不会修改 `PATH`。插件通过 vfox 的环境变量加入 `<路径>\bin`。
- 没有 Hex 预编译包。`VFOX_ELIXIR_MIRROR=hex` 和 `vfox search elixir hex` 都会被拒绝，见 [mirror.md](mirror.md)。

Windows 路径可以包含空格和圆括号，例如 `C:\tools (x86)`。插件目录（位于 `VFOX_HOME` 下）和 SDK 路径都不能包含控制字符或 `" % !`。安装器要求 `/D=` 后的路径不加引号，因此 SDK 路径还要避开 `^ & | < >`。如果看到 `cmd.exe metacharacter` 错误，请检查 `VFOX_HOME` 和 `storage.sdkPath` 后重试。

本页没有在 Windows 上实际测试。Windows 的安装流程由 E2E 测试覆盖，见 [e2e.md](e2e.md)。

### 在 Windows 上卸载

官方安装器为所有 Elixir 版本共用两个注册表项。在 vfox 或 mise 中通过此插件卸载时，如果两项都指向待卸载的版本，插件会静默运行该安装目录下的 `Uninstall.exe` 并等待结束。如果两项指向不同的安装，插件只移除属于当前版本的项。插件不会执行注册表中的命令。

通过 `vfox link` 或 `mise link` 添加的版本，卸载时只移除链接。插件不会运行外部安装的卸载器，也不会修改它的注册表项。

对于由插件安装的版本，如果 `Uninstall.exe` 不存在，插件无需运行卸载器。如果文件无法读取，或者 SDK 目录、其父目录或卸载器是符号链接或目录联接，正常卸载会停止，不会更改注册表或删除 SDK。

插件仅在运行本地清理脚本的 Windows PowerShell 进程中使用 `RemoteSigned`，不会更改已保存的执行策略。组策略仍然生效。

如果清理失败，请查看报错，并用安装时的权限重试。Hex 包不使用 Windows 安装器。

#### 只为一份安装跳过清理

如果 Windows 仍然阻止清理，可以请求跳过清理脚本，直接删除 SDK 目录**及其中的卸载器**。Windows 可能留下指向已删除文件的注册表项。请勿手动删除共享注册表项。

**vfox 原生选项。** 如果 `vfox uninstall --help` 列出了 `--skip-installer-cleanup`（[vfox 1.1.2 起支持](https://github.com/version-fox/vfox/pull/1362)），请从 `vfox list elixir` 中选取一个已安装版本，填写包含 OTP 后缀的完整名称：

```powershell
vfox uninstall --skip-installer-cleanup elixir@1.16.2-elixir-otp-26
```

vfox 会显示目标目录和警告，随后直接删除目录，**不会再次要求确认**。用 `install --as workcopy` 安装的副本可以写成 `elixir@workcopy`。不接受版本别名、前缀、`latest` 或链接的版本。在这些 vfox 版本上，插件会忽略 `VFOX_ASK_SKIP_WINDOWS_CLEANUP`。不加该选项时仍会正常清理，清理失败就停止卸载。

**旧版 vfox 和 mise。** 控制台确认需要 vfox-elixir 1.0.10 或更高版本。更早的插件可能忽略变量，直接按原流程卸载。下例两处都要填写完整的 `名称@版本`，包括 OTP 后缀。如果添加插件时用了 `--alias ex`，安装副本时用了 `--as workcopy`，两处都填 `ex@workcopy`。在 mise 下，即使工具另有别名，变量仍填 `elixir@<版本>`。

一次只处理一个版本，在子进程中执行，让请求随命令结束而失效：

```bat
cmd.exe /d /c "set VFOX_ASK_SKIP_WINDOWS_CLEANUP=elixir@1.16.2-elixir-otp-26&&vfox uninstall elixir@1.16.2-elixir-otp-26"
```

核对控制台显示的目标和目录，在 20 秒内按大写 `S` 跳过清理，或按 `N` 取消。超时、名称不符、处于 CI 环境或没有控制台都会取消卸载。管道传入的 `S` 不能确认。若无法删除目录，vfox 仍会报错，重试时需重新确认。

## Erlang/OTP

所有平台都需要 Erlang/OTP。要选择的版本，以及插件如何找到它，见 [erlang.md](erlang.md)。
