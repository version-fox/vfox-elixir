[中文](zh-CN/erlang.md) | [English](erlang.md)

# Erlang/OTP

Elixir runs on the Erlang virtual machine, so Erlang/OTP must be installed. The plugin declares a dependency on the `erlang` plugin in `metadata.lua`, but vfox does not install dependencies, so install Erlang/OTP yourself.

Two steps need it:

- A source build (Linux and macOS) compiles Elixir with the `erlc` of an Erlang/OTP install.
- Running `elixir`, `iex` or `mix` on any platform needs `erl`.

`vfox exec` adds only the directory of the Elixir it runs to `PATH`, so name Erlang/OTP in the same command: `vfox exec erlang@26.2.3 elixir@1.16.2 -- elixir --version`.

## Install Erlang/OTP with vfox-erlang

[vfox-erlang](https://github.com/version-fox/vfox-erlang) installs Erlang/OTP from source:

```bash
vfox add erlang
vfox install erlang@26.2.3
vfox use -g erlang@26.2.3
```

Building Erlang/OTP needs system packages first. On Ubuntu 24.04 the E2E workflow installs:

```bash
sudo apt-get update -y
sudo apt-get install -y build-essential autoconf m4 libncurses-dev libssl-dev libssh-dev unixodbc-dev xsltproc fop libxml2-utils openjdk-11-jdk
```

On Linux the workflow leaves out wxWidgets: Erlang/OTP builds without it, and its wx applications are not built. On macOS the workflow installs:

```bash
brew install autoconf libxslt fop wxwidgets openssl
```

The package names differ between distributions, so check the vfox-erlang documentation for your system.

On Linux and macOS, keep spaces out of the SDK installation path (`storage.sdkPath` if configured, otherwise `<VFOX_HOME>/cache`). Erlang/OTP's `configure` step does not quote paths, so a space in the path makes its source build fail. On Windows the official installer does not build anything, so the `configure` rule does not apply there.

## Choose a compatible version

Use an Erlang/OTP release that [Elixir supports](https://hexdocs.pm/elixir/compatibility-and-deprecations.html#between-elixir-and-erlang-otp). These are the ranges for recent releases, including [the 1.21 release candidate](https://hexdocs.pm/elixir/1.21.0-rc.0/compatibility-and-deprecations.html#between-elixir-and-erlang-otp).

| Elixir | Supported Erlang/OTP |
| --- | --- |
| 1.20 and 1.21 | 27 to 29 |
| 1.19 | 26 to 28 |
| 1.17 and 1.18 | 25 to 27 |
| 1.16 | 24 to 26 |
| 1.15 | 24 to 26 |
| 1.14 | 23 to 25, and 26 from v1.14.5 |

For `1.16.2`, use Erlang/OTP `26.2.3`, which the examples in this documentation use. The table has no entry for OTP 27 or later with Elixir 1.16. For other versions, read the table for that version: `https://hexdocs.pm/elixir/<version>/compatibility-and-deprecations.html`, for example [the 1.16.2 page](https://hexdocs.pm/elixir/1.16.2/compatibility-and-deprecations.html#between-elixir-and-erlang-otp).

The OTP number in an Elixir name (`-otp-26`, `-elixir-otp-26`) must match the Erlang/OTP you run.

## How the plugin finds erlc

A source build needs an `erlc`. The plugin prints its path before running `make` and puts its directory first on `PATH` for the build.

1. If `erlc` is on `PATH`, the plugin respects your selection. Check the compatibility of this version yourself.
2. Otherwise the plugin looks for a compatible version alongside Elixir, even when Elixir has an alias. It searches `<storage.sdkPath>/erlang` if configured, otherwise `<VFOX_HOME>/cache/erlang`.
3. If vfox has no known compatible version, the plugin checks mise's `installs/erlang` and `installs/vfox-version-fox-vfox-erlang` under `$MISE_DATA_DIR` (default `~/.local/share/mise`).

Within each search step the highest compatible version wins. For example, Elixir 1.16.2 uses OTP 26.2.5.21 over 26.2 or 29.0.6. For the same version the plugin prefers `release/bin`, then `bin`, then `lib/erlang/bin`. OTP's `bootstrap` has no `make` module and is never used.

If the plugin has no compatibility data for the Elixir release, it warns and takes the newest numbered OTP it finds. An OTP with an unrecognized version name is a last resort and also produces a warning. If all candidates are known to be incompatible, the error lists the versions found and the supported range. If no compiler is found, see [troubleshooting.md](troubleshooting.md).

A hex prebuilt install does not look for `erlc`, but it still needs `erl` when you run Elixir.

## Windows

The official Windows installer does not need Erlang/OTP to finish. Running Elixir does: `elixir.bat` calls `erl`. Select Erlang/OTP before you use Elixir:

```powershell
vfox use -g erlang@26.2.3
Invoke-Expression "$(vfox activate pwsh)"
& erl.exe -eval 'erlang:display({otp_release, erlang:system_info(otp_release)}), halt().' -noshell
```

The last command prints the Erlang/OTP major version.
