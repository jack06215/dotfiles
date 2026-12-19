local M = {}

---@param buf integer
local function map_preview_toggle(buf)
  vim.keymap.set("n", "<leader>cp", "<cmd>MarkdownPreviewToggle<cr>", { buffer = buf, desc = "Markdown Preview" })
end

-- markdown-preview.nvim defines its commands only in markdown buffers, so the
-- key is buffer-local too. These keymaps load after VeryLazy, which is after
-- the FileType event of a file named on the command line, so the loop maps the
-- markdown buffers that are already open.
M.create_keymaps = function()
  vim.api.nvim_create_autocmd("FileType", {
    pattern = "markdown",
    callback = function(args)
      map_preview_toggle(args.buf)
    end,
  })

  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype == "markdown" then
      map_preview_toggle(buf)
    end
  end
end

return M
