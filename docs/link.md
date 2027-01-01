[中文](zh-CN/link.md) | [English](link.md)

# Using Elixir that is already on the machine

If Elixir is already installed by the system, asdf, mise, Homebrew, Scoop or the official installer, `vfox link --detect elixir` can adopt it instead of installing another copy. It needs vfox 1.1.0 or later (`vfox --version`).

```bash
vfox link --detect elixir
```

vfox lists what the plugin found and asks which ones to link:

```
Found:
  elixir@1.16.2-otp-26  /path/to/asdf/installs/elixir/1.16.2-otp-26  (installed by asdf)
Link 1 elixir installation(s)?
```

`vfox link --detect -y elixir` links everything without asking. Without a terminal, such as in CI, `-y` is required.

After linking, use the version as usual: `vfox use -g elixir@1.16.2-otp-26`. `vfox uninstall` on a linked version removes only the link. The Elixir installation stays where it is.

vfox skips a candidate when a version with the same name is already installed, when the name is an alias, or when its directory is already linked.

## What it looks for

For mise, the plugin looks for `elixir` under the first configured installation directory: `MISE_INSTALLS_DIR`, `MISE_DATA_DIR/installs`, then `XDG_DATA_HOME/mise/installs`. Otherwise it uses the platform default below. A leading `~` expands to your home directory, or to `MISE_TILDE_HOME` if it is an absolute path.

On Linux and macOS:

- `$HOME/.asdf/installs/elixir`: each subdirectory, named after the directory (asdf).
- `$HOME/.local/share/mise/installs/elixir`: each subdirectory, named after the directory (mise default).
- Homebrew keeps Elixir kegs in `/opt/homebrew/opt`, `/usr/local/opt`, `/home/linuxbrew/.linuxbrew/opt` or `$HOME/.linuxbrew/opt`. The plugin checks `libexec`, then `lib/elixir`, then the keg itself. For example, the current formula links `bin/elixir` to the launcher under `lib/elixir`.
- `/usr/lib/elixir` and `/usr/local/lib/elixir`: each is an install root itself, such as the Elixir from a Linux package manager.
- Each subdirectory of `/usr/local` and `/opt`.
- The `elixir` command on `PATH`, after resolving symbolic links.

On Windows:

- `%USERPROFILE%\scoop\apps\elixir`: each subdirectory (Scoop). The name comes from `VERSION`.
- `%LOCALAPPDATA%\mise\installs\elixir`: each subdirectory, named after the directory (mise default).
- `%ProgramFiles%\Elixir`, `%ProgramFiles(x86)%\Elixir` and `%LOCALAPPDATA%\Programs\Elixir`: each is an install root itself. The name comes from `VERSION`.
- Every line of `where elixir`.

For asdf and mise, the plugin skips links to another entry in the same directory. For example, after `mise install elixir@1.18.4`, it offers `1.18.4`, not the `1`, `1.18` or `global` aliases. It checks only the first link, so a `mise link` to an external installation still appears under its own name.

On Windows the plugin uses Windows PowerShell to read symbolic links and junctions. If the expanded Scoop or mise directory contains a literal `%` or `!`, the plugin skips that directory rather than let `cmd.exe` expand the path. [Link the installation by hand](#linking-by-hand) instead.

A directory is an install root when it contains an executable `bin/elixir` (Windows: `bin\elixir.bat`), and either a `VERSION` file or `lib/elixir/ebin/elixir.app`.

The name is:

- For asdf and mise, the directory name, such as `1.16.2-otp-26`.
- Otherwise the content of `VERSION`, or the version in `lib/elixir/ebin/elixir.app` when there is no `VERSION` file.

A name must start with a letter or digit, contain only letters, digits, `.`, `_`, `+` and `-`, and it cannot be `latest`. Other installations are skipped.

The plugin never reports vfox's own installs under `.vfox` or `.version-fox`, or under `VFOX_HOME`, because vfox already manages them. The same path is reported once, and so is the same name. The first one found wins. The list is sorted by name.

The note after each entry says where the install was found, such as `installed by asdf`, `system Elixir` or `found on PATH`. The note is for information only. Use the name with `vfox use`.

## Linking by hand

Where detection does not look, link the install root yourself. The install root is the directory that holds `bin/` and either `VERSION` or `lib/elixir/ebin/elixir.app`:

```bash
vfox link elixir@1.16.2-otp-26 /path/to/elixir
vfox use -g elixir@1.16.2-otp-26
```

A name for `vfox link` may contain letters, digits, `.`, `_`, `+` and `-`, must start with a letter or digit, and cannot be `latest`. vfox checks that the `bin` directory holds a command before it links.
