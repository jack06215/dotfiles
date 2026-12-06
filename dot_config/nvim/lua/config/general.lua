_G.general_info = {
  username = "jack06215",
  email = "jack06215@gmail.com",
  github = "https://github.com/jack06215",
}

vim.g.personal_options = {
  start_light_env = (vim.env.NVIM_LIGHT_ENV or "0") ~= "0",
  colorscheme = vim.env.NVIM_COLOR or "gruvbox",
  use_transparent = (vim.env.NVIM_USE_TRANSPARENT or "0") ~= "0",
  use_git_plugins = (vim.env.NVIM_DISABLE_GIT or "0") == "0",
  prefix = {
    -- telescope = "<Leader>f",
    -- gitsigns = "<Leader>h",
    -- neogit = "<Leader>g",
    -- language = "<Leader>l",
    -- iron = "<Leader>r",
    -- lsp = "<Leader>k",
    -- neorg = "<Leader>k",
    -- -- virt_notes = "<Leader>v",
    -- vira = "<Leader>v",
    -- dap = "<Leader>d",
  },
  debug = {
    lsp = false,
    null = false,
    neotree = (vim.env.NVIM_NEOTREE_DEV or "0") ~= "0",
  },
  signcolumn_length = 4,
  -- stylua: ignore
  lsp_icons = {
    Array = "󰅪 ",
    Boolean = " ",
    BreakStatement = "󰙧 ",
    Call = "󰃷 ",
    CaseStatement = "󱃙 ",
    Class = " ",
    Color = "󰏘 ",
    Constant = "󰏿 ",
    Constructor = " ",
    ContinueStatement = "→ ",
    Copilot = " ",
    Declaration = "󰙠 ",
    Delete = "󰩺 ",
    DoStatement = "󰑖 ",
    Enum = " ",
    EnumMember = " ",
    Event = " ",
    Field = " ",
    File = "󰈔 ",
    Folder = "󰉋 ",
    ForStatement = "󰑖 ",
    Function = "󰊕 ",
    Identifier = "󰀫 ",
    IfStatement = "󰇉 ",
    Interface = " ",
    Key = "󰌋 ",
    Keyword = "󰌋 ",
    List = "󰅪 ",
    Log = "󰦪 ",
    Lsp = " ",
    Macro = "󰁌 ",
    MarkdownH1 = "󰉫 ",
    MarkdownH2 = "󰉬 ",
    MarkdownH3 = "󰉭 ",
    MarkdownH4 = "󰉮 ",
    MarkdownH5 = "󰉯 ",
    MarkdownH6 = "󰉰 ",
    Method = "󰆧 ",
    Module = "󰏗 ",
    Namespace = "󰅩 ",
    Null = "󰢤 ",
    Number = "󰎠 ",
    Object = "󰅩 ",
    Operator = "󰆕 ",
    Package = "󰆦 ",
    Property = " ",
    Reference = "󰦾 ",
    Regex = " ",
    Repeat = "󰑖 ",
    Scope = "󰅩 ",
    Snippet = "󰩫 ",
    Specifier = "󰦪 ",
    Statement = "󰅩 ",
    String = "󰉾 ",
    Struct = " ",
    SwitchStatement = "󰺟 ",
    Terminal = " ",
    Text = " ",
    Type = " ",
    TypeParameter = "󰆩 ",
    Unit = " ",
    Value = "󰎠 ",
    Variable = "󰀫 ",
    WhileStatement = "󰑖 "
  },
}

vim.g.personal_lookup = {
  ---Lookup value with default key
  ---@param tbl string | table<string, table<string, any>> # lookup table. if string, uses `vim.g.personal_lookup`
  ---@param key string # key to lookup
  ---@param default any? # value to return if key not found. if `nil`, `tbl._` is returned
  ---@return any # value of lookup
  get = function(tbl, key, default)
    local t = type(tbl) == "string" and vim.g.personal_lookup[tbl] or tbl
    if type(t) ~= "table" then
      return nil
    end
    return t[key] or default or t._
  end,
  hlargs = {
    _ = "#ef9062",
    kanagawa = "#E6C384",
  },
  null = {
    _ = {},
    ["f.autopep8"] = { extra_args = { "--max-line-length=120", "--aggressive", "--aggressive" } },
    ["d.flake8"] = { extra_args = { "--max-line-length=120" } },
    -- ["f.black"] = { extra_args = { "--line-length=120" } },
    ["f.isort"] = { extra_args = { "--profile=black" } },
    ["f.nimpretty"] = { extra_args = { "--maxLineLen:120" } },
    ["f.sqlfluff"] = {
      extra_args = {
        vim.env.SQLFLUFF_CONFIG_PATH and string.format("--config=%s", vim.env.SQLFLUFF_CONFIG_PATH)
          or "--dialect=snowflake",
      },
    },
    ["d.sqlfluff"] = {
      extra_args = {
        vim.env.SQLFLUFF_CONFIG_PATH and string.format("--config=%s", vim.env.SQLFLUFF_CONFIG_PATH)
          or "--dialect=snowflake",
      },
    },
  },
}

local is_wsl = (vim.fn.has("wsl") == 1)
local is_win = (vim.fn.has("win32") == 1) or (vim.fn.has("win64") == 1)

if is_wsl or is_win then
  -- By absolute path, never a bare `win32yank.exe`: on WSL2
  -- appendWindowsPath=false keeps Windows dirs off PATH, so the bare name only
  -- resolved in an nvim started from the interactive zsh (which appends
  -- chocolatey's dir) - and elsewhere every yank failed with E475 while
  -- :checkhealth still said OK. On WSL2, ~/.local/bin's pbcopy/pbpaste
  -- (dot_local/bin) wrap win32yank at the path `chezmoi init` found for it.
  local copy, paste
  local bin = vim.fn.expand("~/.local/bin")
  if is_wsl and vim.fn.executable(bin .. "/pbcopy") == 1 then
    copy, paste = { bin .. "/pbcopy" }, { bin .. "/pbpaste" }
  else
    local yank = vim.fn.exepath("win32yank.exe")
    if yank ~= "" then
      copy, paste = { yank, "-i", "--crlf" }, { yank, "-o", "--lf" }
    end
  end
  -- Neither found: leave g:clipboard unset and let nvim's own detection try.
  if copy then
    vim.g.clipboard = {
      name = is_wsl and "win32yank-wsl" or "win32yank-windows",
      copy = { ["+"] = copy, ["*"] = copy },
      paste = { ["+"] = paste, ["*"] = paste },
    }
  end
end

-- plenary.curl and mcphub.nvim write the headers of each curl response to a
-- file in $XDG_RUNTIME_DIR, or in /tmp when that variable is not set. Termux
-- does not set it, and Android does not let apps write to /tmp, so each of
-- their requests fails with curl exit 23. This override gives the Lua code in
-- this nvim $TMPDIR in its place. It does not export the variable: a shell in
-- :terminal would then look for the ssh-agent and atuin sockets under it, and
-- they are not there.
if vim.fn.has("android") == 1 and os.getenv("XDG_RUNTIME_DIR") == nil and vim.env.TMPDIR then
  local getenv, tmpdir = os.getenv, vim.env.TMPDIR
  ---@diagnostic disable-next-line: duplicate-set-field
  os.getenv = function(name)
    local value = getenv(name)
    if value == nil and name == "XDG_RUNTIME_DIR" then
      return tmpdir
    end
    return value
  end
end

-- neovim specific options
vim.opt.completeopt = "menuone,noselect"
vim.opt.cmdheight = 0
vim.opt.exrc = true
vim.opt.signcolumn = "yes:1"
vim.opt.spelloptions = "camel,noplainbuffer"
-- Same reasoning as dot_config/vim/vimrc: `zg` fails with E764 unless
-- 'spellfile' has a value, and nvim only fills it in on its own once a
-- `spell` directory already exists inside 'runtimepath'. Pointing it here
-- also keeps the word list in the repo, where chezmoi syncs it across
-- machines and the dictionary completion source reads it back.
vim.opt.spellfile = vim.fn.stdpath("config") .. "/spell/en.utf-8.add"
vim.opt.ignorecase = true
vim.opt.shortmess:append("C")

-- global status line
vim.opt.laststatus = 3
vim.opt.fillchars = "vert:┃,horiz:━,verthoriz:╋,horizup:┻,horizdown:┳,vertleft:┫,vertright:┣,eob: " -- more obvious separator

local aug = vim.api.nvim_create_augroup("GeneralConfigAUG", { clear = true })
vim.api.nvim_create_autocmd("VimResized", {
  desc = "Resize Splits Automatically for Tmux",
  group = aug,
  pattern = "*",
  command = "wincmd =",
})

vim.api.nvim_create_autocmd("BufWritePre", {
  desc = "Auto Format Japanese Punctuation in Latex Files",
  group = aug,
  pattern = "*.tex",
  command = [[
  normal m`
  silent! %s/、/，/g
  silent! %s/。/．/g
  normal ``
  ]],
})
vim.api.nvim_create_autocmd("TextYankPost", {
  desc = "Highlight Copied Text for a Split Second",
  group = aug,
  callback = function()
    vim.highlight.on_yank({ timeout = 200 })
  end,
})

vim.api.nvim_create_autocmd({ "BufRead", "BufNewFile" }, {
  pattern = { "*.zsh" },
  command = "set filetype=zsh",
})

vim.filetype.add({
  extension = {
    jinja = "jinja",
    jinja2 = "jinja",
    j2 = "jinja",
  },
  pattern = {
    [".*%.sql%.jinja"] = "sqlj",
  },
})

-- Mako-templated Python (e.g. alembic's script.py.mako)
vim.filetype.add({
  pattern = {
    [".*%.py%.mako"] = "python",
  },
})

-- Treat PDFs as plain text so they open as a normal buffer instead of being
-- rendered as an image by snacks.nvim (rendering needs ghostscript/`gs`, which
-- isn't installed). Paired with the `formats` override in
-- lua/plugins/snacks/config.lua that drops "pdf" from the image handler.
vim.filetype.add({
  extension = {
    pdf = "text",
  },
})

-- Chezmoi
vim.filetype.add({
  -- chezmoi source files with no extension are named after their target dotfile
  filename = {
    ["dot_zshrc"] = "zsh",
    ["dot_zshenv"] = "zsh",
    ["dot_zprofile"] = "zsh",
    ["dot_bashrc"] = "bash",
    ["dot_bash_profile"] = "bash",
  },
  pattern = {
    -- any chezmoi template: strip `.tmpl` and re-detect off the inner name,
    -- so it falls through to the filename map above or normal extension matching
    [".*%.tmpl"] = function(path, bufnr)
      local inner = path:gsub("%.tmpl$", "")
      vim.b[bufnr].is_chezmoi_tmpl = true
      return vim.filetype.match({ filename = inner })
    end,
  },
})

-- navi cheatsheets: dot_config/private_navi/**/*.cheat here, and the copies
-- chezmoi places under ~/.config/navi. Highlighted by syntax/cheat.vim, since
-- navi has no tree-sitter grammar. `.cheat.tmpl` needs no entry - the `.*%.tmpl`
-- pattern above strips the suffix and re-detects off the inner name.
vim.filetype.add({
  extension = {
    cheat = "cheat",
  },
})

if vim.env.PYENV_ROOT then
  vim.g.python3_host_prog = vim.env.PYENV_ROOT .. "/versions/global/bin/python"
end
