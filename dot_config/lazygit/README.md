# lazygit config

## Settings

`disableStartupPopups: true` — skips the intro popups lazygit shows on launch.

### gui

- `nerdFontsVersion: "3"` — enables Nerd Font icons (v3 glyph set) in file/branch/commit lists.
- `filterMode: "fuzzy"` — `/` search matches fuzzy substrings instead of requiring an exact substring.
- `showRandomTip: false` — hides the random usage tip shown in the command log on startup.
- `showCommandLog: false` — hides the command log panel.
- `language: "en"` — forces English UI instead of auto-detecting from the system locale.
- `showDivergenceFromBaseBranch: arrowAndNumber` — shows ahead/behind counts (e.g. `↑2 ↓1`) next to branches in the branches panel.

### git

- `overrideGpg` — `true` on macOS only: GPG signs without lazygit leaving its UI, which needs a GUI pinentry (pinentry-mac). Everywhere else gpg-agent uses pinentry-curses, which needs the terminal, so it is `false` there and lazygit hands the terminal over while signing. (`config.yml.tmpl` is a chezmoi template with `[[ ]]` delimiters so that lazygit's own `{{ }}` templates pass through.)
- `parseEmoji: false` — leaves `:emoji:` codes in commit messages as literal text instead of rendering them.
- `localBranchSortOrder: recency` — sorts local branches by last checked-out time instead of commit date.
- `autoForwardBranches: allBranches` — fast-forwards every local branch that's cleanly behind its upstream, not just main/master.
- `pagers` — uses [delta](https://github.com/dandavison/delta) to render diffs with syntax highlighting.

### os

- `editPreset: nvim` — opens files in Neovim, including jump-to-line from the staging view.

## Custom commands

| Key | Context | Command |
|-----|---------|---------|
| `c` | files | Conventional commit |
| `U` | files | Amend all changes into last commit |
| `T` | files | WIP checkpoint commit and push |
| `D` | localBranches | Delete local branches merged into the default branch |
| `w` | localBranches | Watch CI checks for this branch's PR |
| `B` | localBranches | Create PR against a chosen base branch |
| `u` | commits | Find PR containing this commit |

### Conventional commit

- **Command**: prompts for a type and an optional scope, copies the staged diff (`git diff --cached`) to the clipboard via `pbcopy`, then runs `git commit --edit -F <(...)`. This opens `$EDITOR` on a generated message: the `type(scope): ` prefix, a `:wq`/`:q!` reminder, and the staged diff below git's scissors line. The reminder also names `<Space>ac`, the [vim key](/dot_config/vim/README.md#ai-claude) for a draft from Claude. The diff comes from `commit.verbose` in the [git config](/dot_config/git/config.tmpl).
- **Context**: `files`
- **Key**: `c`
- **Why it's useful**: enforces [Conventional Commits](https://www.conventionalcommits.org/) formatting without having to remember or hand-type the syntax every time. lazygit's custom-command prompts only support single-line `input` fields — there's no multiline/textarea prompt type — so getting a real multi-line commit message (subject + wrapped body) means handing off to an actual editor, the same way lazygit's own default `commitChangesWithEditor` (`C`) binding does. The diff is in the editor for reference (e.g. to eyeball or copy specific lines while writing the message), and vim shows it in color because its lines are not comments. git removes the scissors line and everything below it, and the `#` lines, before it creates the commit, so none of it ends up in the actual commit message. The diff is also on the system clipboard via `pbcopy` for pasting elsewhere (a PR description, an LLM prompt, etc).
- **To abort**: in vim, quit without a save: `:q` when the message is only the prefix, or `:q!`. `:cq` always cancels the commit, also after a save. The [vim config](/dot_config/vim/autoload/commitmsg.vim) makes this work, because git itself only looks at the exit code of the editor and the prefix already makes the message non-empty. In another editor, quitting cancels the commit only when the exit code is not 0.

### Amend all changes into last commit

- **Command**: `git add -A && git commit --amend --no-edit`
- **Context**: `files`
- **Key**: `U`
- **Why it's useful**: folds any new or forgotten changes into the previous commit in one step, without opening a commit message editor.

### WIP checkpoint commit and push

- **Command**: `git add -A && git commit -m "WIP: checkpoint" --no-verify && git push`
- **Context**: `files`
- **Key**: `T`
- **Why it's useful**: gives a fast, no-friction save point (skips pre-commit hooks via `skipHookPrefix: WIP`) that's immediately backed up to the remote — handy mid-task or before risky changes.

### Delete local branches merged into the default branch

- **Command**: `git branch --merged $(git symbolic-ref --short refs/remotes/origin/HEAD) | grep -v '^\*' | xargs -r git branch -d`
- **Context**: `localBranches`
- **Key**: `D`
- **Why it's useful**: bulk-cleans stale local branches that have already landed, instead of deleting them one at a time. Requires `origin/HEAD` to be set locally (`git remote set-head origin -a`).

### Watch CI checks for this branch's PR

- **Command**: `gh pr checks --watch`
- **Context**: `localBranches`
- **Key**: `w`
- **Why it's useful**: shows live CI status for the current branch's pull request without leaving the terminal or opening a browser.

### Create PR against a chosen base branch

- **Command**: prompts for a base branch (from `git branch -r`), then runs `gh pr create --web --base <branch>`.
- **Context**: `localBranches`
- **Key**: `B`
- **Why it's useful**: covers PRs that target something other than the repo's default branch (e.g. a release branch), which lazygit's built-in "create pull request" doesn't prompt for.

### Find PR containing this commit

- **Command**: `gh pr list --search "<commit-hash>" --state all --json number,title,url --jq '...'`
- **Context**: `commits`
- **Key**: `u`
- **Why it's useful**: quickly answers "which PR introduced this?" while browsing history, without switching to a browser or the `gh` CLI directly.
