return {
  "yuki-yano/fuzzy-motion.vim",
  -- Not lazy-loaded, for the same reason as skkeleton (see its README).
  -- denops registers `denops/*/main.ts` only when it starts. If this plugin
  -- joins the runtimepath at the first <CR>, denops never registers it, and
  -- `denops#plugin#wait('fuzzy-motion')` blocks every <CR> until its timeout.
  -- lazy.nvim still maps `keys` when the plugin loads at startup.
  lazy = false,
  keys = require("plugins.fuzzy-motion.keymaps").keys,
  dependencies = {
    "vim-denops/denops.vim",
    "lambdalisue/vim-kensaku",
  },
  init = function()
    vim.g.fuzzy_motion_matchers = { "fzf", "kensaku" }
  end,
}
