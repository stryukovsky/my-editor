local map = require "mappings.map"

if not vim.g.neovide then
  return
end

vim.g.neovide_refresh_rate = 60
vim.g.neovide_cursor_vfx_mode = "pixiedust"
vim.g.neovide_floating_blur_amount_x = 8.0
vim.g.neovide_floating_blur_amount_y = 8.0
-- Keep floating windows and popup menus 70% opaque.
vim.opt.winblend = 30
vim.opt.pumblend = 30

-- Neovide forwards Command as <D-…>; it does not paste like a terminal.
local function paste()
  vim.api.nvim_paste(vim.fn.getreg "+", true, -1)
end

map({ "n", "i", "v", "c", "t" }, "<D-v>", paste, { silent = true, desc = "Neovide paste" })
map("v", "<D-c>", '"+y', { silent = true, desc = "Neovide copy" })

local workspaces = require "moonshine.projects.workspaces"
local tabs = require "moonshine.projects.tabs"
local modes = { "n", "i", "v", "c", "t" }
map(modes, "<C-t>", tabs.open, { silent = true, desc = "New project tab" })
for _, key in ipairs { "<C-q>", "<A-q>" } do
  map(modes, key, function()
    workspaces.navigate(-1)
  end, { silent = true, desc = "Previous project tab" })
end
for _, key in ipairs { "<C-e>", "<A-e>" } do
  map(modes, key, function()
    workspaces.navigate(1)
  end, { silent = true, desc = "Next project tab" })
end
map(modes, "<C-w>", tabs.close, { silent = true, desc = "Close project tab" })
for index = 1, 9 do
  map(modes, "<C-" .. index .. ">", function()
    local tab = vim.api.nvim_list_tabpages()[index]
    if tab then
      vim.api.nvim_set_current_tabpage(tab)
    end
  end, { silent = true, desc = "Go to project tab " .. index })
end
map(modes, "<C-v>", paste, { silent = true, desc = "Neovide paste" })
map(modes, "<C-z>", "<Nop>", { desc = "Do not suspend Neovide" })
