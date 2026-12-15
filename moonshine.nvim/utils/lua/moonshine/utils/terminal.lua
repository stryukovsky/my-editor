local M = {}

---@return boolean
function M.is_ghostty()
  return vim.env.TERM_PROGRAM == "ghostty" or vim.env.TERM == "xterm-ghostty"
end

---@return boolean
function M.is_kitty()
  local listen_on = vim.env.KITTY_LISTEN_ON
  return (type(listen_on) == "string" and listen_on ~= "") or vim.env.TERM == "xterm-kitty"
end

function M.open(cwd, opts)
  return require("moonshine.projects.tabs").open_at(cwd, opts)
end

return M
