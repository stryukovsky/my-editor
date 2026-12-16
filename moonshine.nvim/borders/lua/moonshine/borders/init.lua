local M = {}

-- Neovim order: top-left corner, then clockwise.
local chars = {
  solid = { " ", " ", " ", " ", " ", " ", " ", " " },
  rounded = { "╭", "─", "╮", "│", "╯", "─", "╰", "│" },
  single = { "┌", "─", "┐", "│", "┘", "─", "└", "│" },
}

-- Solid borders reserve padding without drawing lines in Neovide.
-- A nil override lets plugins keep their own terminal layout.
function M.neovide_override()
  return vim.g.neovide and "solid" or nil
end

function M.float()
  return M.neovide_override() or "rounded"
end

function M.square()
  return M.neovide_override() or "single"
end

function M.telescope_chars(style)
  local border = chars[style]
  if border then
    -- Telescope orders the sides first, then the corners.
    return {
      border[2],
      border[4],
      border[6],
      border[8],
      border[1],
      border[3],
      border[5],
      border[7],
    }
  end
end

-- Native completion can reuse its documentation float between candidates.
function M.apply(win)
  local style = M.float()
  local current = vim.api.nvim_win_get_config(win).border
  if not vim.deep_equal(current, chars[style]) then
    vim.api.nvim_win_set_config(win, { border = style })
  end
end

return M
