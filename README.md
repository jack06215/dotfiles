# My custom `dotfiles`

Personal dotfiles for macOS (primary), WSL2, Linux, Termux and Windows.
[chezmoi](https://www.chezmoi.io/) manages them.

## Quick start

On macOS, Linux or WSL2:

1. Install chezmoi.
2. Run these commands:

   ```sh
   mkdir -p ~/workspace/jack06215
   git clone https://github.com/jack06215/dotfiles ~/workspace/jack06215/dotfiles
   chezmoi init --apply --source ~/workspace/jack06215/dotfiles
   ```

3. Run the setup script. It installs Homebrew, the packages and the
   runtimes in `.tool-versions`, then applies the dotfiles again:

   ```sh
   ~/setup.sh
   ```

4. Open a new terminal session.

`setup.sh` supports macOS on arm64, Debian 12 and 13, Ubuntu 22.04, 24.04 and
26.04 (WSL2 included), and Termux. If a step fails, the script continues and
lists the failed steps at the end.

On Termux (Android):

1. Install the Termux, Termux:API and Termux:Boot apps from the same source,
   F-Droid or GitHub. The add-ons must have the same signature as Termux.
2. Run these commands:

   ```sh
   pkg install git chezmoi
   mkdir -p ~/workspace/jack06215
   git clone https://github.com/jack06215/dotfiles ~/workspace/jack06215/dotfiles
   chezmoi init --apply --source ~/workspace/jack06215/dotfiles
   ```

3. Run `~/setup.sh`. It installs the packages in
   [`pkgfiles/termux`](pkgfiles/termux), Claude Code and the monorepo's Termux
   build, then applies the dotfiles again. Android asks for the storage
   permission, and the Claude Code installer asks two questions.
4. Open a new Termux session. If `setup.sh` reported
   `termux-services not running yet`, run `~/setup.sh` again in the new
   session, because the session that installs termux-services cannot start
   services.

On Windows 11:

1. Run `wsl --install` and reboot when it asks.
2. Install PowerShell 7, and do the next steps in a new PowerShell 7 terminal
   (`pwsh`). `setup.ps1` stops on Windows PowerShell 5.1.

   ```powershell
   winget install --id Microsoft.PowerShell --exact --accept-package-agreements
   ```

3. Let local scripts run, and install Git:

   ```powershell
   Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned
   winget install --id Git.Git --exact --accept-package-agreements
   ```

4. In an elevated PowerShell 7 (`Start-Process pwsh -Verb RunAs`), install
   Chocolatey and chezmoi. Then open a new elevated PowerShell 7, so that
   `choco` and `chezmoi` are on `PATH`.

   ```powershell
   Set-ExecutionPolicy Bypass -Scope Process -Force
   [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
   Invoke-Expression ((New-Object Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))
   choco install chezmoi --yes
   ```

5. In the new elevated shell, clone the repo, apply it and run `setup.ps1`. It
   installs the Chocolatey and winget packages, the PowerShell modules and a
   Nerd Font, then applies the dotfiles again. Add `-IncludeMinGW` for the
   winlibs GCC toolchain, or `-IgnoreChecksums` for packages published without
   a checksum.

   ```powershell
   git clone https://github.com/jack06215/dotfiles $HOME\workspace\jack06215\dotfiles
   chezmoi init --apply --source $HOME\workspace\jack06215\dotfiles
   pwsh -File $HOME\setup.ps1
   ```

6. Open a new PowerShell 7 terminal that is not elevated.

## How it works

- **Machine data.** `chezmoi init` renders
  [`.chezmoi.toml.tmpl`](.chezmoi.toml.tmpl) into
  `~/.config/chezmoi/chezmoi.toml`. The template records the OS, the
  architecture, WSL2 and `IS_COMPANY_MACHINE`. It also reads per-machine paths
  from [`.chezmoidata/lookups.toml`](.chezmoidata/lookups.toml). Templates read
  the result as `.myComputer.*`, `.wsl.*`, `.xdg.*` and other keys.
  [`.chezmoiignore`](.chezmoiignore) uses the same data to skip files that do
  not apply to the machine. The template also finds the Windows home and the
  paths of the Windows apps (WSL2).

> [!IMPORTANT]
> Only `chezmoi init` sets the machine data. After you edit
> `.chezmoi.toml.tmpl` or `lookups.toml`, run `chezmoi init` again.
> `chezmoi apply` warns when the template changed.

- **XDG Base Directory.** [`dot_zshenv.tmpl`](dot_zshenv.tmpl) sets the base
  directories from the
  [XDG Base Directory Specification](https://specifications.freedesktop.org/basedir-spec/basedir-spec-0.8.html)
  version 0.8.
  It also points cargo, go, npm, poetry, docker, gnupg, git, rustup and other
  tools at them. These settings keep `$HOME` clean. The
  [Arch wiki](https://wiki.archlinux.org/title/XDG_Base_Directory) lists the
  variable that each tool needs.
- **Version manager.** mise installs the runtimes that
  [`dot_tool-versions.tmpl`](dot_tool-versions.tmpl) pins, and puts them on
  `PATH`. The work Mac uses asdf, because the scripts of its monorepo call
  asdf. The `versionManager` table in
  [`.chezmoidata/lookups.toml`](.chezmoidata/lookups.toml) sets the tool for
  each machine. Templates read this table on each apply, so a change to it
  needs no `chezmoi init`. On Termux, mise installs only the pins whose builds
  run on Android. [`dot_config/mise/config.toml`](dot_config/mise/config.toml)
  disables the others, and Termux's packages provide them.
- **System Settings (macOS).**
  [`.chezmoiscripts/run_onchange_after_macos-defaults.sh.tmpl`](.chezmoiscripts/run_onchange_after_macos-defaults.sh.tmpl)
  writes the System Settings values with `defaults`. Then it restarts the Dock,
  Finder and ControlCenter. To track one more setting, add a `defaults write`
  line to the script. Trackpad, mouse and input-source settings apply only
  after the next logout. The accessibility settings need Full Disk Access for
  the terminal.
- **Windows config (WSL2).** Windows apps (WezTerm, GlazeWM, Zebar, VS Code,
  Firefox, Windows Terminal, PowerShell, Kanata, AutoHotkey) read their config
  from the Windows home. `chezmoi apply` in WSL does not write there. When one
  of these files changes,
  [`.chezmoiscripts/run_onchange_after_push-windows-configs.sh.tmpl`](.chezmoiscripts/run_onchange_after_push-windows-configs.sh.tmpl)
  copies it to the Windows home. If the Windows copy is different from the last
  copy that the script wrote, the script first saves it as
  `<name>.chezmoi-backup-<timestamp>`.

## Layout

The tree lists only the paths whose names do not say what they hold. The
GitHub file list shows the other paths.

```text
.
├── .chezmoi.toml.tmpl      machine data template
├── .chezmoidata/           lookup tables
├── .chezmoitemplates/      lookup helpers
├── .chezmoiscripts/        run_ scripts
├── dot_zshenv.tmpl         ~/.zshenv (XDG, tool env, ZDOTDIR)
├── dot_tool-versions.tmpl  runtime pins (mise; asdf on the work Mac)
├── dot_config/
│   ├── claude/             Claude Code config + skills/ → ../../skills
│   ├── tock/               time tracker
│   ├── private_pet/        snippets (zsh + nushell)
│   ├── private_navi/       cheatsheets (zsh + nushell)
│   └── windows-terminal/, powershell/   (Windows)
├── dot_local/
│   ├── bin/                zshfn (zsh functions as commands) + clipboard shims
│   └── share/              tool data (tock, gnupg, lynx, posting)
├── dot_glzr/               GlazeWM + Zebar (Windows)
├── dot_orca/               Orca keybindings
├── dot_termux/             app config + Termux:Boot scripts (Termux)
├── keyboards/              HHKB Studio keymaps, imported by hand (repo only)
└── Library/                launchd agent for the ollama service (macOS)
```

Files for repository maintenance:

| Path | Purpose |
| --- | --- |
| [`Brewfile.tmpl`](Brewfile.tmpl), [`brewfiles/`](brewfiles/) | Homebrew manifests, one for each OS (macOS, WSL2). `Brewfile.tmpl` renders the applicable one to `~/Brewfile`. |
| [`pkgfiles/termux`](pkgfiles/termux) | The package manifest (Termux). |
| [`tools/termux-docker/`](tools/termux-docker/) | A Dockerfile that builds the Termux setup as an image for a PC. |
| [`tools/setup/`](tools/setup/), [`MODULE.bazel`](MODULE.bazel) | Bazel targets for `bazel run` only. They regenerate the brewfiles, the VS Code extension list (macOS, WSL2) and the PowerToys config (Windows). |
| [`tools/claude-test/`](tools/claude-test/) | Tests of `claude_overnight`, `claude_factory_run` and `claude_factory_dashboard` in [`claude.zsh.tmpl`](dot_config/zsh/src/claude.zsh.tmpl), and of the [agent-hatch](dot_config/tmux/agent-hatch/) picker. They start no real `claude` or notification. Only `test_claude_factory_tmux.zsh` starts a real tmux: two servers of its own, on private sockets. `zsh tools/claude-test/run.zsh` runs them all. |
| [`tools/vim-test/`](tools/vim-test/) | Tests of the vim commit buffer, and of the git and lazygit config behind it. `zsh tools/vim-test/run.zsh` runs them all. See [`dot_config/vim/README.md`](dot_config/vim/README.md). |
| [`skills/`](skills/) | Claude Code skills. [`dot_config/claude/skills/`](dot_config/claude/skills/) links each skill into `~/.config/claude/skills`, so edits take effect without `chezmoi apply`. `claude-demo-night` is linked only on Termux. |

## Shell (zsh)

zsh reads `.zshrc` from `$ZDOTDIR` (`~/.config/zsh`).
[`dot_config/zsh/dot_zshrc`](dot_config/zsh/dot_zshrc) sources
`~/.zshrc.flywheel` if that file exists. Then it sources
[`dot_config/zsh/src/init.zsh.tmpl`](dot_config/zsh/src/init.zsh.tmpl), which
loads the modules in `dot_config/zsh/src/` in this fixed order:

```mermaid
flowchart TD
  subgraph s1 [" "]
    direction LR
    a1[private credentials] --> a2[core] --> a3[OS pre-init] --> a4[zsh_python_init] --> a5["asdf or mise, rbenv, gum"] --> a6["functions, patch_functions"]
  end
  subgraph s2 [" "]
    direction LR
    b1[vi_mode] --> b2["zinit (starts zsh-vi-mode)"] --> b3["history, path"] --> b4[completion] --> b5[carapace]
  end
  subgraph s3 [" "]
    direction LR
    c1["atuin, fzf, starship, zoxide"] --> c2[domain modules] --> c3["alias, keybinds"] --> c4[OS post-init]
  end
  s1 --> s2 --> s3
```

Read the graph row by row, from left to right. The last box in a row loads
before the first box in the next row. Each box names one or more files in
`dot_config/zsh/src/`, without the `.zsh` extension. A box with commas loads
its files in that order. `rbenv.zsh` loads only when `ZSH_RUBY_MANAGER=rbenv`.

Some labels are not file names:

- **private credentials** is `~/.zshrc.local`. This file is not in the
  repository.
- **OS pre-init** and **OS post-init** are the files for the current OS. On
  macOS, `darwin_pre_init.zsh` and `darwin.zsh` load first, and
  `darwin_post_init.zsh` loads last. WSL2 and Termux use the matching `wsl` and
  `termux` files. Plain Linux has no OS files.
- **domain modules** are the modules for single tools, for example `aws.zsh`,
  `gh.zsh`, `pet.zsh` and `tock.zsh`.

**The order is important.** `zsh-vi-mode` starts when `zinit.zsh` sources it.
All modules after that point (atuin, fzf, pet, navi, `keybinds.zsh`) set their
key bindings on top of it. If you move one of these modules above `zinit.zsh`,
the plugin overwrites that module's key bindings and shows no error.

Set `ZSH_DEBUG_INIT=1` to print which OS branch `init.zsh` takes. Set
`ZSH_PROFILE_STARTUP=1` to profile startup with zprof.

| File in `dot_config/zsh/src/` | Purpose |
| --- | --- |
| [`core.zsh`](dot_config/zsh/src/core.zsh) | History options, and the `is_macos`, `is_wsl` and `is_termux` functions. |
| [`vi_mode.zsh`](dot_config/zsh/src/vi_mode.zsh) | Settings for `zsh-vi-mode`. The plugin reads `ZVM_*` when `zinit.zsh` sources it, so this file must load before `zinit.zsh`. |
| [`zinit.zsh`](dot_config/zsh/src/zinit.zsh) | Loads the plugins. `zsh-vi-mode` must stay first, then fzf-tab, syntax highlighting, autosuggestions and completions. |
| [`gh.zsh`](dot_config/zsh/src/gh.zsh) | `ghpr` (an fzf PR picker), CI watchers and a command that creates draft PRs. |
| [`claude.zsh.tmpl`](dot_config/zsh/src/claude.zsh.tmpl) | `claude_team`, `claude_memory` (shows Claude Code's auto-memory in fzf), `claude_overnight`, `claude_factory_run` and `claude_factory_dashboard`. `claude_overnight` starts a headless task in auto mode in a tmux session of its own, with every permission rule in force. Its budget is 20 USD, or the amount of `--max-budget-usd`. `prefix + u` opens it in a popup, where the top pane shows the progress. `claude_overnight_watch` shows the same progress in any terminal. When Claude stops, `claude_overnight` runs each command of the "Done when" section of the task and shows pass or fail. `claude_factory_run <plan>...` runs one or more plans of the monorepo's `claude_factory` in a tmux session of its own, one after the other. It starts nothing if it cannot read one of them. Its window has three named panes: Progress shows where each plan stands, Live shows what the agent or the check does now, and the Event log has the lines of the driver. The session is `factory-<plan>`, or `factory-<first plan>+<number of the others>` for a queue. A second dashboard of the same plan gets `-2` at the end of the name. `claude_factory_dashboard <plan>` opens Progress and Live again, each one that is missing. It works for any plan of a queue, and also after the end of the run. It does not take you there: use `M-s` or `tmux attach`. The run has a row on `prefix + u` until you close this dashboard. The row has the name `claude-factory` when no agent works. A plan that completes gets a draft pull request, if the plan describes one. `--no-draft-pr` turns that off. On a company machine, it is off, and `--draft-pr` turns it on. When the run ends, the window shows the new commits, and a notification gives the result. A notification can also come during the run, and it names the tmux session. The driver of the monorepo sends one when an agent waits for a usage limit, and when a plan of a queue did not complete and the queue goes on. The README of `claude_factory` in the monorepo describes these two events. For this, the launcher gives the driver the flag `--notify-command`, but only when the driver knows it. With an older checkout of the monorepo, only the notification at the end comes. A `--notify-command` of your own replaces the notifications during the run. The three panes stay open until you press a key in the Event log: `q` closes the tmux session, and Enter closes Progress and Live and gives a shell. When the session closes, a terminal that switched to it, such as with `M-s`, shows another session, most often the one from before. If there is no other session, the terminal leaves tmux. |
| [`pet.zsh`](dot_config/zsh/src/pet.zsh), [`navi.zsh`](dot_config/zsh/src/navi.zsh) | Snippet pickers on `Ctrl-O` and `Ctrl-G`. `Ctrl-S` is the tmux prefix, so zsh never receives it. |
| [`tock.zsh`](dot_config/zsh/src/tock.zsh) | Time tracking with tock. See [`dot_config/tock/README.md`](dot_config/tock/README.md). |
| [`tmux.zsh`](dot_config/zsh/src/tmux.zsh) | `work` opens an editor, logs and shell layout in a new tmux window. See [`dot_config/tmux/README.md`](dot_config/tmux/README.md#the-coding-layout). |
| [`wezterm.zsh`](dot_config/zsh/src/wezterm.zsh) | `wezterm_config` changes the WezTerm opacity and blur live. |
| [`orca.zsh`](dot_config/zsh/src/orca.zsh) | `orca_settings_check` compares the Orca settings with the values that these dotfiles need. |
| [`poetry.zsh`](dot_config/zsh/src/poetry.zsh) | `activate_poetry_env` shows all Poetry environments in fzf. |
| [`zsh_python_init.zsh.tmpl`](dot_config/zsh/src/zsh_python_init.zsh.tmpl) | Exports `ZSH_PYTHON_BIN`, `LLM_BIN`, `RUFF_BIN` and `ALEMBIC_BIN` from the monorepo venv. |
| [`android_sdk.zsh`](dot_config/zsh/src/android_sdk.zsh) | `setup_android_dev_tool` installs the Android SDK and emulators for Flutter, without Android Studio (macOS). See [`tools/setup/README.md`](tools/setup/README.md#android-sdk). |
| [`darwin.zsh`](dot_config/zsh/src/darwin.zsh) | macOS helpers. `setup_ios_dev_tool` installs the iOS Simulator and CocoaPods for Flutter. See [`tools/setup/README.md`](tools/setup/README.md#ios-simulator). |
| [`travel_mode.zsh`](dot_config/zsh/src/travel_mode.zsh) | `travel_mode` makes this Mac a Tailscale exit node (macOS, not on a company machine). See [Travel mode](#travel-mode). |
| [`notify.zsh`](dot_config/zsh/src/notify.zsh) | `notify()` for all platforms. |
| [`functions.zsh`](dot_config/zsh/src/functions.zsh), [`git.zsh`](dot_config/zsh/src/git.zsh), [`search.zsh`](dot_config/zsh/src/search.zsh), [`chezmoi.zsh`](dot_config/zsh/src/chezmoi.zsh), [`jira.zsh`](dot_config/zsh/src/jira.zsh), [`meetingbar.zsh.tmpl`](dot_config/zsh/src/meetingbar.zsh.tmpl) | General helpers. |
| [`aws.zsh`](dot_config/zsh/src/aws.zsh), [`bazel.zsh`](dot_config/zsh/src/bazel.zsh), [`k8s.zsh`](dot_config/zsh/src/k8s.zsh), [`mysql.zsh`](dot_config/zsh/src/mysql.zsh.tmpl), [`dart.zsh`](dot_config/zsh/src/dart.zsh) | Shortcuts for these tools. |
| [`executable_sleep.zsh.tmpl`](dot_config/zsh/src/executable_sleep.zsh.tmpl), [`executable_wakeup.zsh.tmpl`](dot_config/zsh/src/executable_wakeup.zsh.tmpl) | sleepwatcher hooks. They run a Teamspirit clock-in and clock-out script (macOS). |

## Travel mode

`travel_mode on` makes a home machine a
[Tailscale exit node](https://tailscale.com/kb/1103/exit-nodes). Your other
devices, such as a phone or a travel router, can then use the internet through
your home connection. [`travel_mode.zsh`](dot_config/zsh/src/travel_mode.zsh)
does this on macOS, and
[`travel_mode.ps1`](dot_config/powershell/Modules/MyModule/Functions/Network/travel_mode.ps1)
does it on Windows.

Before you leave home:

1. Run `travel_mode on`. On Windows, use PowerShell 7 and not WSL2. The command
   installs Tailscale if it is missing, and stops the machine from sleeping on
   AC power. On Windows, it also stops sleep on battery, for a power cut.
2. Sign in to Tailscale when the command asks.
3. Open the [admin page](https://login.tailscale.com/admin/machines). Approve
   the exit node, and disable key expiry for the machine.
4. Run `travel_mode`. It must show `Exit node: approved` and
   `Key expiry: never`.
5. Install Tailscale on a phone and turn off its Wi-Fi. Select the exit node,
   then make sure that a "what is my IP" page shows your home address.

To use the exit node from devices that do not have Tailscale, set up a
[travel router](docs/travel-router.md).

`travel_mode off` withdraws the exit node and restores the sleep settings.

> [!IMPORTANT]
> Use the Windows machine as the main exit node. After a restart, it connects
> before you sign in. A Mac connects only after you log in, so a restart stops
> its exit node until you are back. A Mac also sleeps when you close its lid.
