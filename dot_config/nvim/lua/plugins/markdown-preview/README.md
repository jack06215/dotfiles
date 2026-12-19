# markdown-preview

[iamcco/markdown-preview.nvim](https://github.com/iamcco/markdown-preview.nvim)
shows the Markdown buffer as a web page in a browser, and updates the page as
you type. The page draws Mermaid diagrams, so this is how to see them on
Termux, where snacks.nvim cannot draw images in the terminal.

In a Markdown buffer, `<leader>cp` runs `:MarkdownPreviewToggle`. The key is in
[`lua/config/keymaps/markdown-preview.lua`](../../config/keymaps/markdown-preview.lua).
In VS Code, the same key opens VS Code's own preview to the side.

- **The server runs on node.** After an install or an update, lazy.nvim runs
  `npm install` in the plugin's `app` folder. The plugin's own installer has
  no prebuilt server for Termux (Linux aarch64). npm rewrites `app/yarn.lock`,
  so the build then restores it, because lazy.nvim does not update a plugin
  with local changes.
- **On Termux, the page opens in the Android browser.** `termux-open-url`
  sends the URL to the default browser, which loads the page from
  `localhost`. Use split screen to see the buffer and the page together.

The config is in [`config.lua`](config.lua).
