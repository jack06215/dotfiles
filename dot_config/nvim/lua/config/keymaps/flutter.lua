local M = {}

M.create_keymaps = function()
  vim.keymap.set("n", "<leader>Fa", function()
    require("utils.devices").launch_android()
  end, { desc = "Launch Android Emulator" })

  if vim.fn.has("mac") == 1 then
    vim.keymap.set("n", "<leader>Fi", function()
      require("utils.devices").launch_ios()
    end, { desc = "Launch iOS Simulator" })
  end
end

return M
