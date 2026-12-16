-- Run: nvim --clean --headless -l tests/floating_borders.lua
local root = vim.fn.getcwd()
vim.opt.runtimepath:append(root)
vim.opt.runtimepath:append(root .. "/moonshine.nvim/borders")
vim.opt.runtimepath:append(root .. "/moonshine.nvim/input")
vim.opt.runtimepath:append(root .. "/moonshine.nvim/native_completion")
local borders = require "moonshine.borders"
package.loaded["mappings.map"] = vim.keymap.set
require("moonshine.input").setup()

local function padded(border)
  return vim.deep_equal(border, { " ", " ", " ", " ", " ", " ", " ", " " })
end

local preview_buf = vim.api.nvim_create_buf(false, true)
local preview_win = vim.api.nvim_open_win(preview_buf, false, {
  relative = "editor",
  row = 0,
  col = 0,
  width = 20,
  height = 2,
  border = "single",
})
vim.fn.complete_info = function()
  return { preview_winid = preview_win, preview_bufnr = preview_buf }
end
package.preload["render-markdown"] = function()
  error "Not needed for border tests"
end
package.loaded["native_completion.integration"] = {}

for _, neovide in ipairs { false, true } do
  vim.g.neovide = neovide
  dofile(root .. "/lua/options.lua")
  dofile(root .. "/lua/configs/completion.lua")
  local expected = neovide and "solid" or "rounded"
  assert(vim.o.winborder == expected, "floating window default")
  assert(vim.o.pumborder == expected, "completion menu default")
  assert(borders.square() == (neovide and "solid" or "single"), "square border")
  local picker_border = borders.telescope_chars(borders.float())
  local theme_border = borders.telescope_chars(borders.neovide_override())
  if neovide then
    assert(padded(picker_border) and padded(theme_border), "Telescope padding")
  else
    assert(picker_border[1] == "─" and picker_border[5] == "╭", "Telescope border order")
    assert(theme_border == nil, "Telescope keeps themed terminal borders")
  end

  vim.ui.input { prompt = "Border test" }
  local input_win = vim.api.nvim_get_current_win()
  local input = vim.api.nvim_win_get_config(input_win)
  assert(input.border[1] == (neovide and " " or "╭"), "input border")
  assert(input.title[2][1] == " Border test ", "input title")
  vim.api.nvim_win_close(input_win, true)

  local peek
  package.loaded.lspeek = {
    setup = function(config)
      peek = config
    end,
  }
  dofile(root .. "/lua/configs/lspeek.lua")
  assert(peek.window.border == expected, "LSP peek border")

  local notify_config
  local original_notify = vim.notify
  package.loaded.notify = {
    setup = function(config)
      notify_config = config
    end,
  }
  dofile(root .. "/lua/integrations/notify.lua").setup()
  vim.notify = original_notify
  vim.api.nvim_win_set_config(preview_win, { border = "rounded" })
  notify_config.on_open(preview_win)
  assert(
    vim.wo[preview_win].winblend == (neovide and 100 or 0),
    "notification transparency"
  )
  assert(
    padded(vim.api.nvim_win_get_config(preview_win).border) == neovide,
    "notification border"
  )

  vim.api.nvim_win_set_config(
    preview_win,
    { border = neovide and "rounded" or "none" }
  )
  local documentation = require "native_completion.documentation"
  documentation.schedule()
  vim.wait(20)
  local border = vim.api.nvim_win_get_config(preview_win).border
  assert(padded(border) == neovide, "completion documentation border")
  if not neovide then
    assert(border[1] == "╭", "terminal documentation stays rounded")
  end
end

vim.api.nvim_win_close(preview_win, true)
vim.api.nvim_buf_delete(preview_buf, { force = true })
print "floating borders: passed (terminal and Neovide)"
