return {
  {
    "iamcco/markdown-preview.nvim",
    ft = { "markdown" },
    -- mkdp#util#install() downloads a prebuilt server only for x86 Linux and
    -- macOS, so on Termux (Linux aarch64) it installs nothing. With
    -- app/node_modules in place, the plugin starts app/index.js with node,
    -- which works on every machine.
    --
    -- npm takes the dependency versions from app/yarn.lock. The server needs
    -- them: with the newest versions, it does not start. npm also rewrites
    -- app/yarn.lock (registry URLs and hashes, not versions), and lazy.nvim
    -- does not update a plugin that has modified tracked files, so the build
    -- restores the file. --no-save stops npm from writing package-lock.json.
    build = "cd app && npm install --no-save && git checkout -- yarn.lock",
    init = function()
      if vim.fn.has("android") == 1 then
        -- The server runs mkdp_browser with the page URL. Its default,
        -- xdg-open, goes through termux-open's broadcast; termux-open-url
        -- starts the browser directly. The browser reaches the server on
        -- localhost because Termux and Android apps share the network.
        vim.g.mkdp_browser = "termux-open-url"
      end
    end,
  },
}
