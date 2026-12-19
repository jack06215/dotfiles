return {
  {
    "iamcco/markdown-preview.nvim",
    ft = { "markdown" },
    -- mkdp#util#install() downloads a prebuilt server only for x86 Linux and
    -- macOS, so on Termux (Linux aarch64) it installs nothing. With
    -- app/node_modules in place, the plugin starts app/index.js with node,
    -- which works on every machine.
    build = "cd app && npm install",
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
