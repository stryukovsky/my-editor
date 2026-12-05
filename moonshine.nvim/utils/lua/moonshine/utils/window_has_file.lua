---@param win integer
---@param filename string
---@return boolean
return function(win, filename)
  return vim.api.nvim_win_is_valid(win)
    and vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win)) == vim.fn.fnamemodify(filename, ":p")
end
