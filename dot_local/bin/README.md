# ~/.local/bin

chezmoi installs this folder as `~/.local/bin` (`$XDG_BIN_HOME`).
[`dot_zshenv.tmpl`](../../dot_zshenv.tmpl) puts it at the front of `PATH`.

## zshfn: zsh functions as commands

A zsh function exists only in an interactive shell. Neovim's `!cmd`, xargs,
Makefiles and git aliases run `$SHELL -c`, which reads only `.zshenv`. For them,
the function does not exist.

[`executable_zshfn`](executable_zshfn) solves this. Each symlink to it is a
command. `zshfn` reads the symlink name, sources the libraries for that name
from `$ZDOTDIR/src`, and calls the function with the same arguments.

| Command | Libraries in [`dot_config/zsh/src/`](../../dot_config/zsh/src/) |
| --- | --- |
| `s3_fetch_blob` | `aws.zsh` |
| `claude_cmds`, `claude_factory_report` | `claude.zsh` |
| `claude_factory_dashboard`, `claude_factory_run` | `pycli.zsh`, `claude.zsh` |
| `gbp`, `gcg` | `git.zsh` |
| `jqc`, `jqf` | `jq.zsh` |
| `share` (Termux only) | `termux_share.zsh` |
| `tk`, `tockpick` | `tock.zsh` |
| `workpick` | `tmux.zsh` |

To make a zsh function a command:

1. Add `<name> <library>.zsh` to the `funcs` map in `executable_zshfn`. If the
   function calls one of another library, list both in quotes, in the order to
   source them: `<name> '<other>.zsh <library>.zsh'`.
2. In this folder, create `symlink_<name>` with the text `zshfn`. chezmoi makes
   `~/.local/bin/<name>` a symlink to `zshfn`.
3. Run `chezmoi apply`.

Do not copy the function body into a script in this folder. The symlink runs
the one copy in `src/`.

A `pycli` tool from the monorepo needs no symlink, because
[`pycli.zsh.tmpl`](../../dot_config/zsh/src/pycli.zsh.tmpl) makes a zsh
function for each tool. Add a symlink only when a non-interactive caller needs
the tool.

chezmoi does not delete a file that leaves the source. When you delete a
`symlink_<name>`, also delete `~/.local/bin/<name>` by hand.

## Shims

[`.chezmoiignore`](../../.chezmoiignore) installs each shim only on the
platforms that need it.

| File | Platform | Purpose |
| --- | --- | --- |
| [`executable_pbcopy.tmpl`](executable_pbcopy.tmpl), [`executable_pbpaste.tmpl`](executable_pbpaste.tmpl) | WSL2, Termux | The macOS clipboard commands, for tmux, lazygit and scripts. On WSL2 they use `win32yank.exe`. On Termux they use `termux-clipboard-set` and `termux-clipboard-get`, which need the Termux:API app. macOS has the real commands in `/usr/bin`. |
| [`symlink_powershell.exe`](symlink_powershell.exe) | WSL2 | Puts the Windows `powershell.exe` on `PATH`. `appendWindowsPath=false` keeps Windows programs off `PATH`, but some tools look for this one by name, for example the image paste in Neovim. |
| [`executable_pinentry-wslg`](executable_pinentry-wslg) | WSL2 | The pinentry for gpg-agent. It runs `pinentry-qt` on the Wayland platform of Qt, because the X11 window draws black under WSLg. |
| [`executable_duckdb-ui`](executable_duckdb-ui) | Termux | `duckdb -ui`, the DuckDB UI. Termux's `duckdb` cannot load the `ui` extension, because DuckDB publishes no extensions for Android. The script runs the official glibc build of the CLI, at the version of Termux's `duckdb` package, through the glibc loader from `glibc-runner`. The first run of a version downloads that build to `~/.duckdb/cli/<version>/duckdb`. Open http://localhost:4213 in the Android browser. With `--server` as the first argument, it starts only the web server and opens no browser; Tasker starts it so while the phone is plugged in (see `tasker/README.md`). |
| [`executable_lightpanda`](executable_lightpanda) | Termux | The [Lightpanda](https://github.com/lightpanda-io/browser) headless browser. Lightpanda publishes no Android build, so the script runs the official Linux arm64 build through the glibc loader from `glibc-runner`. The script pins the release; set `LIGHTPANDA_VERSION` to use a different one. The first run of a version downloads that build to `$XDG_DATA_HOME/lightpanda/<version>/lightpanda`. Lightpanda looks for CA certificates only in Linux folders that Android does not have, so the script gives Termux's CA file to each command that loads pages (`serve`, `fetch`, `mcp`, `agent`, `run`) with `--ca-cert`. It sets `LIGHTPANDA_DISABLE_TELEMETRY`, which turns off Lightpanda's usage telemetry. |
| [`executable_playwright-node`](executable_playwright-node) | Termux | The Node.js that Playwright for Python starts its driver with. [`termux_pre_init.zsh`](../../dot_config/zsh/src/termux_pre_init.zsh) sets `PLAYWRIGHT_NODEJS_PATH` to it. Termux's `node` reports the platform `android`, which Playwright rejects, so the script runs the glibc Node.js in the same Playwright package, through the glibc loader from `glibc-runner`. Playwright itself must be in a venv on a glibc Python, because its wheels are for glibc Linux. In the monorepo, `uv run --no-project --with playwright python SCRIPT` makes one on the patched Python that `.python-version` names. To drive a browser, connect to one that runs already, for example with `chromium.connect_over_cdp("ws://127.0.0.1:9222")` to `lightpanda serve`. |

On Termux, Android drops a copy of about 1 MB or more without an error. For a
copy over 512 KB, `pbcopy` reads the clipboard back and exits with an error if
the copy did not arrive. In termux-docker, which has no Android system, both
commands stop with an error at once. `termux-clipboard-set` and
`termux-clipboard-get` would wait for the Termux:API app, which the image does
not have.
