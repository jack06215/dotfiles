# Claude Code

chezmoi installs this folder as `~/.config/claude`.
[`dot_zshenv.tmpl`](../../dot_zshenv.tmpl) sets `CLAUDE_CONFIG_DIR` to that
folder, so Claude Code reads it instead of `~/.claude`.

| File | Purpose |
| --- | --- |
| [`CLAUDE.md`](CLAUDE.md) | Instructions for every project. They tell Claude which style guide in `coding_style_guides/` to read before it edits a shell or Markdown file, how to run `gh` and `git` without a prompt, and where to create git worktrees. |
| [`coding_style_guides/`](coding_style_guides/) | Condensed Google style guides for shell and Markdown, copied from `docs/coding_style_guides` in the monorepo. These copies apply in any repo, not only the monorepo. `shell.md` asks for the `#!/usr/bin/env bash` shebang, or the full Termux path in a script that runs only on Termux, and adds rules for zsh. Make a change in both places. |
| [`settings.json.tmpl`](settings.json.tmpl) | The settings: model, permissions, sandbox, hooks and status line. |
| [`executable_statusline_command.sh`](executable_statusline_command.sh) | The status line script. On macOS, `#!/usr/bin/env bash` can find only `/bin/bash` 3.2, so it uses no bash 4 features. |
| [`executable_termux-notify.sh`](executable_termux-notify.sh) | Termux only. The hook that posts an Android notification when Claude Code waits for you. |
| [`overnight-task.md`](overnight-task.md) | The task template for `claude_overnight` in [`claude.zsh.tmpl`](../zsh/src/claude.zsh.tmpl). With no task on the command line, the function opens a copy in `$EDITOR`. It removes the HTML comments before Claude reads the task. When Claude stops, it runs each command of the "Done when" section and shows pass or fail. |
| [`agents/`](agents/) | Subagents: `bazel-verify`, `cpp-explore`, `deep-reflector`, `insight-documenter` and `instruction-reflector`. |
| [`output-styles/`](output-styles/) | Output styles. `stop-being-nice` makes Claude a blunt advisor that challenges plans and assumptions. To select it, type `/output-style stop-being-nice`. |
| [`skills/`](skills/) | One relative symlink for each skill, to its folder in [`skills/`](../../skills/) at the repository root. A skill edit takes effect without `chezmoi apply`. A new skill needs a `symlink_<skill>.tmpl` here, a copy of any other one. [`.chezmoiignore`](../../.chezmoiignore) leaves out the Termux-only skill `claude-demo-night` on the other machines. |

## What the settings template changes for each machine

- **Model.** `opus[1m]` on a company machine, because that account has the
  1M-context entitlement. `opus` on all other machines.
- **Extra directory.** On a personal machine that has the monorepo checkout,
  Claude Code can also read the monorepo.
- **Termux.** The status line and the hook commands run through `bash`. On
  Termux, Claude Code runs without termux-exec, so a `#!/usr/bin/env bash`
  line does not work.

## Hooks

- **agent-hatch.** On each session event, a hook runs
  [`dot_config/tmux/agent-hatch/hooks/executable_status.sh`](../tmux/agent-hatch/hooks/executable_status.sh).
  The script records the status of the session (busy, waiting, idle or gone)
  on its tmux pane. The tmux picker on `prefix`, then `u`, and the status bar
  show that status.
- **Orca.** Orca installs its own hook in `~/.claude/settings.json`, which
  Claude Code does not read because of `CLAUDE_CONFIG_DIR`. Thus this template
  calls the Orca hook script on the same events. The hook does work only in an
  Orca pane.
- **Termux notifications.** On Termux only, a hook runs
  [`executable_termux-notify.sh`](executable_termux-notify.sh). It posts an
  Android notification on a permission prompt, on a question from Claude Code
  and when a turn ends. It removes the notification when you send a prompt or
  the session ends. The other machines rely on the terminal bell.
