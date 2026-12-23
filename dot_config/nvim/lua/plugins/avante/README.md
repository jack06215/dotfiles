# avante

[yetone/avante.nvim](https://github.com/yetone/avante.nvim) is an AI side panel
in the style of Cursor. It runs Claude Code (`provider = "claude-code"`) in
agentic mode. See [Claude Code](#claude-code).

## Setup

1. Sign in with `claude` in a terminal one time. For Copilot, also run
   `:Avante copilot login` one time. avante shows a GitHub device code and
   saves its own credentials in `~/.local/share/nvim/avante/copilot/`, so it
   needs no API key. It does not read the tokens of copilot.lua or copilot.vim.
2. Run `:Lazy sync`. On Windows and Linux, the build step runs `:AvanteBuild`,
   which downloads the release libraries. On macOS and Termux, the build step
   compiles the libraries with cargo (`rust` in the Brewfile and in the Termux
   package list). The first build takes a long time, and avante shows
   `missing avante_templates` until it is done. The Termux build leaves out
   `avante_html2md`, which does not compile on Android, so the agent's `fetch`
   tool does not work there. See [Versions](#versions).
3. Press `<leader>aa` to open the panel. Press `<leader>a?` to select a model.
   The list comes from your Copilot plan. Set `providers.copilot.model` in
   [`config.lua`](config.lua) to one of those IDs.

Put project instructions in `avante.md` at the repository root.

## Models

| Provider | Model |
| --- | --- |
| Claude Code (default) | The model of your Claude Code settings. Press `<leader>aM` to change it. |
| Copilot | `claude-opus-5.6`, for the chat and for edits. avante does not send the `xhigh` effort in `config.lua` to Copilot for Claude models. |
| Ollama | `qwen3.6:35b`, with a context of 20000 tokens. |

Ollama shows in the model list (`<leader>a?`) only when a server answers at
`http://127.0.0.1:11434`. The list then has all the models of that server,
and the 20000-token context applies to each of them.

## Versions

macOS uses the `main` branch. The other platforms use the `v0.5.0` tag.

- `main` needs the `avante_llm` library, and no release has it, so only a
  cargo build makes it. Windows and Linux download the release libraries, and
  `avante_llm` is not known to compile on Android.
- On `v0.5.0`, `<leader>ae` with Claude Code removes the selected lines.
  `main` has the fix (upstream commit `d8f04b9`). On those platforms, change
  to Copilot before an inline edit, or press `u` to undo.
- [`lazy-lock.json`](/dot_config/nvim/lazy-lock.json) has the `main` commit of macOS.
  `:Lazy restore` and a first install ignore the tag and check out that
  commit on all platforms. `:Lazy update` then goes back to `v0.5.0`.
- Remove the pin in [`config.lua`](config.lua) when a release after `v0.5.0`
  has `avante_llm`.

## Claude Code

The panel runs your installed Claude Code, through the Agent Client Protocol
(ACP). Claude Code uses its own sign-in, so sign in with `claude` in a
terminal first. `:AvanteSwitchProvider copilot` changes to Copilot. Add
`--save` to keep the choice after a restart.

- `setup.sh` installs the adapter, `@agentclientprotocol/claude-agent-acp`,
  with the other global npm packages.
- [`config.lua`](config.lua) gives the adapter the path of `claude` in
  `CLAUDE_CODE_EXECUTABLE`. Without it, the adapter runs its own copy of
  Claude Code, and npm installs no copy for Termux.
- The session starts in the `permissions.defaultMode` of your Claude Code
  settings. In this config that is `default`, so Claude Code asks before it
  edits a file or runs a command. Press `<leader>am` to change the mode, and
  `<leader>aM` to change the model.

## Settings

The agent settings (ignored files, tools, MCP) apply to Copilot and Ollama.
Claude Code uses its own tools, permissions and MCP servers.

- Inline suggestions are off, because avante with Copilot sends too many API
  requests.
- The agent cannot read files that git ignores, for example `.env`.
- The agent can use the read-only tools without asking: `view`, `ls`, `glob`,
  `grep` and `get_diagnostics`. It asks before all other tools, for example
  before it runs a command or writes a file.
- MCP tools come from mcphub.nvim. See [`../mcphub/`](../mcphub/).
- The selector (`@file`, models, history) uses snacks through
  [`selector.lua`](selector.lua). It reads the file list one time and builds a
  preview only for the item under the cursor. avante's own snacks selector
  read every matching file at each key.

## Keys

The default keys of avante. avante sets each key only when it is free.
which-key shows them as the `Avante` group.

| Key | Action |
| --- | --- |
| `<leader>aa` | Ask, or open the panel. In visual mode, ask about the selection. |
| `<leader>an` | New ask. |
| `<leader>ae` | Edit the selected block. |
| `<leader>at` | Show or hide the panel. |
| `<leader>af` | Focus the panel. |
| `<leader>ar` | Refresh. |
| `<leader>aS` | Stop the request. |
| `<leader>a?` | Select a model. |
| `<leader>ah` | Chat history. avante saves each chat in `~/.local/state/nvim/avante/`. |
| `<leader>ac` | Add the current buffer to the context. |
| `<leader>aB` | Add all buffers to the context. |

In the panel:

| Key | Action |
| --- | --- |
| `A`, `a` | Apply all changes, or the change at the cursor. |
| `r`, `e` | Retry, or edit the request. |
| `@`, `d` | Add a file, or remove a file. |
| `<Tab>` | Go to the next window. |
| `q` | Close. |

In a diff conflict: `co` ours, `ct` theirs, `ca` all theirs, `cb` both, `]x`
and `[x` next and previous.

In the input, `@` adds a mention (`@codebase`, `@diagnostics`, `@file`,
`@buffers`) and `/` runs a command (`/new`, `/clear`, `/compact`, `/commit`).
blink-cmp-avante completes both.
