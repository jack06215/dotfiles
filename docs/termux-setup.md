# Termux setup

This guide sets up an Android phone with this repository's configuration in
[Termux](https://termux.dev). The phone gets the same shell and editor setup as
the other machines, but without Homebrew or asdf. Homebrew does not support
Android, and the asdf tools need glibc, which Android cannot run.
[`pkgfiles/termux`](../pkgfiles/termux) replaces both.

## Set up a new phone

1. Install Termux, Termux:API (for the clipboard) and Termux:Boot from the
   same source (F-Droid or GitHub). The add-ons must have the same signature as
   the app.
2. Install git and chezmoi:

   ```sh
   pkg install git chezmoi
   ```

3. Clone the repository and apply it:

   ```sh
   mkdir -p ~/workspace/jack06215
   git clone https://github.com/jack06215/dotfiles ~/workspace/jack06215/dotfiles
   chezmoi init --apply --source ~/workspace/jack06215/dotfiles
   ```

4. Run the setup script:

   ```sh
   ~/setup.sh
   ```

   Some steps wait for input. Android asks for the storage permission, and the
   Claude Code installer asks two questions.

5. Open a new Termux session. If `setup.sh` reported
   `termux-services not running yet`, run `~/setup.sh` again in the new
   session. The session that installs termux-services cannot start services.

## What `setup.sh` does

chezmoi writes [`executable_setup.sh.tmpl`](../executable_setup.sh.tmpl) to
`~/setup.sh`. On Termux, the script does these steps in this order:

| Step | What it does |
| --- | --- |
| Termux packages | Upgrades the installed packages. Then it installs the packages in `pkgfiles/termux` with apt-get. The `*-repo` entries go first, because they add the apt sources for the other packages. |
| Go tools | Builds tock into `~/.local/bin` with `go install`. Termux has no package for it. |
| Yarn v4 | Enables the corepack that comes with nodejs-lts. The shims go into `~/.local/bin`. |
| npm globals | Installs the same list as on the other machines, without mermaid-cli. Puppeteer has no Chrome build for Android. |
| gh extensions, tmux plugins | The same as on the other machines. |
| Termux app | Sets zsh as the login shell. If `ls` cannot read `~/storage/shared`, it runs `termux-setup-storage` and waits up to a minute for you to grant the storage permission. Then it installs PlemolJP Console NF as `~/.termux/font.ttf`. |
| sshd, ssh-agent | Writes `~/.ssh/authorized_keys` from the public keys of the GitHub account. Then it enables sshd (port 8022) and ssh-agent with termux-services. |
| Claude Code | Runs [`tools/setup/termux_install_claude_code.sh`](../tools/setup/termux_install_claude_code.sh), which comes from claude-code-android. |
| Monorepo | Clones the monorepo and runs its `tools/termux/setup.sh`. That script installs Bazel and the other packages that it needs, and makes the Bazel build of the monorepo work on Termux. |
| Dotfiles | Applies the dotfiles again and reloads the Termux settings. This apply also installs the Python tools (see [Python tools from pip](#python-tools-from-pip)). |

## Run it again

`setup.sh` skips each step that is already done, so you can run it again at any
time. If a step fails, the script continues. At the end, it lists the failed
steps and exits with status 1.

`setup.sh` does not rebuild tock when `~/.local/bin/tock` exists. To rebuild
it, delete that file and run `~/setup.sh` again.

`setup.sh` does not run the `tools/termux/setup.sh` of the monorepo when
`tools/termux/generated.bazelrc` exists in the monorepo. After you change the
Python or Node pin, run that script yourself.

## Run the setup on a PC

[`tools/termux-docker/`](../tools/termux-docker/) builds a Docker image from
the official termux-docker image, with the packages in `pkgfiles/termux` and
these dotfiles. Its [README](../tools/termux-docker/README.md) tells how to
build it and how the container differs from the phone.

## Python tools from pip

Some Python tools have no Termux package, for example dagster, dbt, llm and
pre-commit. pip installs them into Termux's Python from
[`pkgfiles/termux-pip.txt`](../pkgfiles/termux-pip.txt).
[`pkgfiles/termux-pip-overrides.txt`](../pkgfiles/termux-pip-overrides.txt)
holds versions that must break a pin, and the comment on each line tells why.

A `pkg upgrade` to a new minor version of Python (3.14 to 3.15, for example)
breaks all these commands. Each Python version has its own site-packages, and
the first line of each command names the old interpreter. To install the
tools again, run `chezmoi apply`. The script
[`run_onchange_after_install-termux-pip-tools.sh.tmpl`](../.chezmoiscripts/run_onchange_after_install-termux-pip-tools.sh.tmpl)
runs again when the Python version or one of the two files changes.

- **Prefer a Termux package.** When Termux has a package for a tool, put it
  in `pkgfiles/termux` and not in `termux-pip.txt`. Termux builds its packages
  again for each Python version, and pip can then use them, for example
  numpy, pandas, grpcio and cryptography. PyPI has no Android wheels for
  these, so pip would compile them from source.
- **Rust packages take a long time.** pip compiles a package that has no
  Android wheel. A Rust package can take many minutes on a phone. pip keeps
  the wheels that it builds, so a second install of the same version is fast.
- **Use pip, not `uv tool` or `uv pip`.** A `uv tool` environment cannot use
  the packages that Termux installs, so it compiles grpcio and numpy from
  source. `uv pip` replaces Termux's python-grpcio with a build from source.

## Package manifest

`pkgfiles/termux` lists the packages, one on each line. `setup.sh` reads it from
the repository each time it runs, so an edit needs no `chezmoi apply`.

To regenerate the manifest from the packages on the phone, run this command in
Termux:

```sh
"$(chezmoi source-path)/tools/setup/generate-termux-packages.sh"
```

[`tools/setup/generate-termux-packages.sh`](../tools/setup/generate-termux-packages.sh)
leaves out the Termux base system and the packages in its `EXCLUDED` list. To
exclude a package, add it to `EXCLUDED`. Do not delete its line from the
manifest, because the next run adds it again.

## Share links and files to Termux

When you share to Termux from another app, Termux runs a script in `~/bin`
and shows its menu in a new session. The menu shows only the actions that fit
the link or file and whose tools are installed. Transmission is not in
`pkgfiles/termux`, so install it yourself for the torrent action.

| You share | Termux runs | Actions |
| --- | --- | --- |
| A web link | [`termux-url-opener`](../bin/executable_termux-url-opener) | GitHub: PR checks, view and diff, issue view, clone to `~/workspace/<owner>/<repo>`. YouTube: video to `Movies/YouTube`, mp3 to `Music/Samsung/YouTube`, subtitles, summary. X, Instagram, TikTok, Reddit, Vimeo, Facebook, niconico, bilibili and Twitch: video to `Movies/<site>`. SoundCloud. All links: add to the inbox, summary, a chat with Claude about the page, copy, open in the browser, QR code on the screen or as an image to share, download. |
| A file, or text that is not a link | [`termux-file-editor`](../bin/executable_termux-file-editor) | Torrent or magnet link: add to Transmission. Text: edit, copy, add to the inbox, translate between English and Japanese, proofread, view Markdown with glow. Image: read the text with Claude, shrink for upload. PDF: summary. All files: move to shared Downloads, delete. |

Both scripts use the helpers in
[`termux_share.zsh`](../dot_config/zsh/src/termux_share.zsh).

- **Termux closes the session when an action ends**, unless the action
  failed. An action that shows something to read waits for a key first: a
  view, PR checks, a QR code, or a confirmation such as "Added to", "Moved
  to" or "Copied.".
- **Downloads run in the background.** You can close the session at once.
  A notification shows while the download runs, then shows the result. When a
  download fails, tap the notification to open its log. The logs are in
  `~/.cache/termux-share/logs`. If yt-dlp fails, update it first with
  `pkg upgrade python-yt-dlp`, because YouTube changes often break old
  versions. Install yt-dlp from the Termux package, not with pip. A Python
  upgrade breaks the commands that pip installed, because their first line
  names the old interpreter. The Termux package gets a new build for each
  Python upgrade.
- **A finished video or mp3 download has a Share button** in its
  notification. The button opens Android's share sheet for the file, so you
  can send it to a chat app, or to a computer with Quick Share.
- **Video downloads and shrunk images are added to Android's media index.**
  Music and gallery apps show only the files in that index, and Android does
  not add the files that Termux writes. After a yt-dlp download or a shrink,
  the script runs `termux-media-scan` on the file. To add a file that is
  already on the phone, run `termux-media-scan <file>`, or
  `termux-media-scan -r <folder>` for a whole folder.
- **The inbox** is one Markdown file, `~/storage/shared/Documents/inbox.md`.
  It is on shared storage, so note apps and sync apps can read it. To use a
  different file, export `SHARE_INBOX` in
  [`dot_zshenv.tmpl`](../dot_zshenv.tmpl). The scripts are not interactive
  shells, so they read only `~/.zshenv`. Each entry is one list item
  with a timestamp.
- **The Claude actions** use `claude -p`: summaries, translations,
  proofreading and the text in an image. A YouTube summary uses the English or
  Japanese subtitles of the video. A PDF summary uses the text of the PDF, or
  Claude reads the pages as images if the PDF is a scan. After the result,
  the script offers to share it to an app, copy it, or add it to the inbox.
- **Claude gets only the tools that the action needs.** The shared content
  comes from other people, so text in it must not be able to make Claude run
  commands or read your files. A text action gets no tools. A page summary
  gets only WebFetch. An image or a scanned PDF gets only Read, in a temporary
  folder that holds only a copy of the file. "Ask Claude about the page" is a
  normal Claude session in `~/.cache/termux-share/claude`, where you approve
  each tool.
- **Termux saves a shared file in `~/downloads` first.** That folder is in
  Termux's private storage, so other apps cannot read it. The actions that use
  up the file (copy, add to the inbox, add the torrent, move, shrink and the
  Claude actions) delete the copy. Edit and view keep it.
- **`share` sends a file or text to another app** through Android's share
  sheet: `share report.pdf`, `git diff | share`. It works in scripts and
  Neovim too, through [zshfn](../dot_local/bin/README.md). The other app reads
  the file through Termux:API, so a file in Termux's private storage works.
  Use `share`, not `termux-share` directly: `termux-share` shares for viewing
  unless you give `-a send`, and its `-t` option breaks a title that has a
  space.

## chezmoi on Termux

- chezmoi reports `.chezmoi.os` as `android`, not `linux`. The Termux branches
  in the templates test for `android`.
- The app and Termux:Boot read their files from `~/.termux`. For this reason,
  their config is in [`dot_termux/`](../dot_termux/), not in `dot_config/`.

## Phone-only commands

| Command | What it does |
| --- | --- |
| `caffeinate [cmd ...]` | Holds the Termux wake lock while `cmd` runs, so that Android does not let the CPU sleep and stop a long job. Without `cmd`, it holds the lock until Ctrl-C. `-t secs` holds it for that many seconds. |
| `open path-or-url` | Opens a file or URL in its Android app, through `termux-open`. |
| `termux_config [setting [value]]` | Changes a Termux app setting and reloads Termux. With no value, it shows a picker. `toggle` switches a setting that has two values. The choice goes to `~/.local/state/termux/config.json`, which [`termux.properties.tmpl`](../dot_termux/termux.properties.tmpl) reads, so `chezmoi apply` keeps it. The settings are listed below. |

`termux_config` settings:

| Setting | Values | What it does |
| --- | --- | --- |
| `extraKeys` | `on`, `off` | Shows or hides the extra keys row. Hiding it keeps the layout for when you show it again. |
| `extraKeysLayout` | `vim`, `tmux`, `minimal` | `vim` has vim commands on its popups. `tmux` sends the `M-` bindings and the `C-s` prefix from [`tmux.conf`](../dot_config/tmux/tmux.conf): window and pane moves, splits, zoom, copy mode, paste and the which-key menu. Swipe up on a key for its second action. `minimal` is one row: ESC, TAB, CTRL, ALT and the arrows. |
| `extraKeysHeight` | `small`, `normal`, `large` | Sets the height of each extra keys row to 0.8, 1 or 1.25 times the Termux default. Use `large` when the keys are hard to hit, for example on the Fold's cover screen. |
| `backKey` | `back`, `escape` | `escape` makes Android's back button or gesture send ESC, which is useful in nvim. The back gesture then no longer hides the keyboard or leaves the app. |
| `volumeKeys` | `virtual`, `volume` | `virtual` makes Volume Down act as CTRL and Volume Up as an extra keys layer. `volume` gives the buttons back to the media volume. |
| `keyboardToggle` | `show/hide`, `enable/disable` | What the keyboard toggle button does. `enable/disable` keeps the on-screen keyboard away while a hardware keyboard is in use. |
| `bell` | `vibrate`, `ignore` | tmux forwards the bell from every window, so a bell from any program in any window makes the phone vibrate. `ignore` silences it, for meetings or at night. |
| `theme` | `mocha`, `latte` | Writes `~/.termux/colors.properties` from the Catppuccin colours in [`catppuccin.toml`](../.chezmoidata/catppuccin.toml). `latte` is the light flavour, which is easier to read in sunlight. It also switches Termux's drawer and dialogs (`night-mode`) between dark and light. It changes Termux's own colours only. nvim (gruvbox, dark) and the tmux status bar keep their own colours. |
| `charInput` | `off`, `on` | Turns on Termux's workaround for a Samsung keyboard bug, where letters do not appear until you press Enter. Use it only if you see that bug. |
| `externalApps` | `off`, `on` | Lets other apps run commands in Termux, for example Tasker through Termux's command intent. The app must also hold Termux's RUN_COMMAND permission. Leave it off unless you use that. |

The template also turns on `terminal-onclick-url-open`, so tapping a URL in the terminal opens it.
