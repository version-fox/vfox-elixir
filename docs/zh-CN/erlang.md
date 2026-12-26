[中文](erlang.md) | [English](../erlang.md)

# Erlang/OTP

Elixir 运行在 Erlang 虚拟机上，所以必须先安装 Erlang/OTP。插件在 `metadata.lua` 中声明了对 `erlang` 插件的依赖，但 vfox 不会安装依赖，请自行安装 Erlang/OTP。

有两个步骤需要它：

- 源码构建（Linux 和 macOS）用某个 Erlang/OTP 安装中的 `erlc` 编译 Elixir。
- 在任何平台上运行 `elixir`、`iex` 或 `mix` 都需要 `erl`。

`vfox exec` 只把所运行的 Elixir 的目录加入 `PATH`，所以请在同一条命令中写出 Erlang/OTP：`vfox exec erlang@26.2.3 elixir@1.16.2 -- elixir --version`。

## 用 vfox-erlang 安装 Erlang/OTP

[vfox-erlang](https://github.com/version-fox/vfox-erlang) 从源码安装 Erlang/OTP：

```bash
vfox add erlang
vfox install erlang@26.2.3
vfox use -g erlang@26.2.3
```

编译 Erlang/OTP 前需要先装一些系统包。下面是 E2E 工作流在 Ubuntu 24.04 上安装的包：

```bash
sudo apt-get update -y
sudo apt-get install -y build-essential autoconf m4 libncurses-dev libssl-dev libssh-dev unixodbc-dev xsltproc fop libxml2-utils openjdk-11-jdk
```

在 Linux 上，工作流没有安装 wxWidgets：Erlang/OTP 不带它也能编译，只是不会构建其中的 wx 应用。macOS 上，工作流安装的是：

```bash
brew install autoconf libxslt fop wxwidgets openssl
```

不同发行版的包名不同，请以 vfox-erlang 的文档为准。

在 Linux 和 macOS 上，请让 SDK 安装路径不含空格（已配置 `storage.sdkPath` 时使用它，否则为 `<VFOX_HOME>/cache`）。Erlang/OTP 的 `configure` 步骤不会给路径加引号，路径中有空格时源码构建会失败。Windows 上的官方安装器不做编译，因此上面 `configure` 的规则不适用于 Windows。

## 选择兼容的版本

请使用 [Elixir 支持的 Erlang/OTP 版本](https://hexdocs.pm/elixir/compatibility-and-deprecations.html#between-elixir-and-erlang-otp)。下表列出近期版本的兼容范围，包括 [1.21 候选版本](https://hexdocs.pm/elixir/1.21.0-rc.0/compatibility-and-deprecations.html#between-elixir-and-erlang-otp)。

| Elixir | 支持的 Erlang/OTP |
| --- | --- |
| 1.20 和 1.21 | 27 到 29 |
| 1.19 | 26 到 28 |
| 1.17 和 1.18 | 25 到 27 |
| 1.16 | 24 到 26 |
| 1.15 | 24 到 26 |
| 1.14 | 23 到 25，从 v1.14.5 起支持 26 |

使用 Elixir `1.16.2` 时，请选择 Erlang/OTP `26.2.3`，本文档的示例都是这个组合。该表没有列出 Elixir 1.16 与 OTP 27 或更高版本的组合。其他版本请查看对应版本的表：`https://hexdocs.pm/elixir/<版本>/compatibility-and-deprecations.html`，例如 [1.16.2 的页面](https://hexdocs.pm/elixir/1.16.2/compatibility-and-deprecations.html#between-elixir-and-erlang-otp)。

Elixir 名字中的 OTP 编号（`-otp-26`、`-elixir-otp-26`）必须与你运行的 Erlang/OTP 一致。

## 插件如何找到 erlc

源码构建需要一个 `erlc`。插件会在运行 `make` 前打印所选编译器的路径，并在构建期间把它所在的目录放到 `PATH` 最前面。

1. 如果 `PATH` 上已有 `erlc`，插件会使用你选定的版本。请自行确认兼容性。
2. 否则，插件会在 Elixir 所在的 vfox SDK 安装根目录中查找兼容版本，Elixir 使用别名时也一样。已配置 `storage.sdkPath` 时查找 `<storage.sdkPath>/erlang`，否则查找 `<VFOX_HOME>/cache/erlang`。
3. 如果 vfox 中没有已知兼容的版本，插件会查找 mise 数据目录下的 `installs/erlang` 和 `installs/vfox-version-fox-vfox-erlang`。数据目录由 `$MISE_DATA_DIR` 指定，默认为 `~/.local/share/mise`。

每一步都选择兼容的最高版本。例如，Elixir 1.16.2 会从 OTP 26.2、26.2.5.21 和 29.0.6 中选择 26.2.5.21。同一版本优先使用 `release/bin`，其次是 `bin` 和 `lib/erlang/bin`。OTP 的 `bootstrap` 没有 `make` 模块，插件不会使用它。

如果插件还不知道该 Elixir 版本的兼容范围，就会发出警告并选取版本号最高的 OTP。只有没有其他合适版本时，插件才会使用无法识别版本号的 OTP，并发出警告。如果找到的版本全都不兼容，错误信息会列出这些版本和支持范围。如果找不到编译器，请参阅 [troubleshooting.md](troubleshooting.md)。

Hex 预编译包的安装不查找 `erlc`，但运行 Elixir 时仍需要 `erl`。

## Windows

Windows 官方安装器不需要 Erlang/OTP 也能完成安装。但运行 Elixir 需要：`elixir.bat` 会调用 `erl`。使用 Elixir 之前，请先选择 Erlang/OTP：

```powershell
vfox use -g erlang@26.2.3
Invoke-Expression "$(vfox activate pwsh)"
& erl.exe -eval 'erlang:display({otp_release, erlang:system_info(otp_release)}), halt().' -noshell
```

最后一条命令会输出 Erlang/OTP 的主版本号。
