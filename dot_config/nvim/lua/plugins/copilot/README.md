# copilot

[CopilotC-Nvim/CopilotChat.nvim](https://github.com/CopilotC-Nvim/CopilotChat.nvim)
adds a chat with GitHub Copilot. Its model is `claude-sonnet-4`.

CopilotChat signs in by itself. If `~/.config/github-copilot/hosts.json` or
`apps.json` holds a token, it uses that token. If not, at the first request it
shows a GitHub device code and saves the new token in
`~/.local/share/nvim/copilot_chat/tokens.json`.

This config has no Copilot inline completion.

The config is in [`config.lua`](config.lua).
