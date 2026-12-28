# Claude Code instructions

## Coding style

Before you write or edit one of these files, read its style guide and follow
it. Where a project's own style guide or lint config disagrees, the project
wins.

- Shell scripts and zsh config (`*.sh`, `*.zsh`, `.zshrc`, files with a bash,
  sh or zsh shebang): `~/.config/claude/coding_style_guides/shell.md`
- Markdown (`*.md`): `~/.config/claude/coding_style_guides/markdown.md`

## Commands and the sandbox

- Run `gh` and `git` without `dangerouslyDisableSandbox`, each alone in its Bash
  call: no pipe, `;`, `cd` or redirect. The settings then run them outside the
  sandbox, and the flag only adds a prompt. Use `--jq` in place of a pipe, and
  `gh --repo` in place of `cd`.
- `git -C <path>` runs in the sandbox. Set the flag for it only after it failed
  there.
- Create git worktrees in `~/workspace/worktrees/<repo>-<topic>`, not beside the
  checkout. On personal machines, the sandbox lets commands write there.
