local notify = require "integrations.notify"
local kitten = require "moonshine.projects.kitten"
local workspaces = require "moonshine.projects.workspaces"
local terminal = require "moonshine.utils.terminal"

local M = {}

local function open_tab(path, opts)
  if vim.g.neovide then
    workspaces.new(path)
    return true
  end

  if terminal.is_ghostty() then
    local cwd = path or vim.fn.getcwd()
    vim.fn.jobstart(
      { "ghostty", "--working-directory=" .. cwd },
      { detach = true }
    )
    return true
  end

  if terminal.is_kitty() then
    if not path then
      return kitten.launch { type = "tab" }
    end
    return kitten.launch {
      type = "tab",
      cwd = path,
      location = "neighbor",
      -- Load .zshrc and keep the terminal open after Neovim exits.
      argv = opts and opts.argv
        or { "zsh", "--login", "-i", "-c", "nvim; exec zsh --login -i" },
    }
  end

  notify.send(
    opts and opts.source or "Terminal",
    "Open a terminal from Ghostty or Kitty first",
    vim.log.levels.WARN
  )
  return false
end

function M.open()
  return open_tab()
end

---@param path string
---@param opts? { source?: string, argv?: string[] }
---@return boolean
function M.open_at(path, opts)
  if not path or path == "" then
    local source = opts and opts.source or "Terminal"
    notify.send(source, "No working directory provided", vim.log.levels.WARN)
    return false
  end
  return open_tab(path, opts)
end

function M.close()
  if vim.g.neovide then
    workspaces.close()
    return
  end

  if terminal.is_ghostty() or not terminal.is_kitty() then
    notify.send("Tabs", "No Neovide or Kitty tab to close", vim.log.levels.WARN)
    return
  end

  local window_id = vim.env.KITTY_WINDOW_ID
  if not window_id or not window_id:match "^[1-9]%d*$" then
    notify.send("Tabs", "Invalid KITTY_WINDOW_ID", vim.log.levels.WARN)
    return
  end

  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].modified then
      notify.send(
        "Tabs",
        "Save or discard this tab's modified buffers before closing",
        vim.log.levels.WARN
      )
      return
    end
  end
  kitten.close_tab(window_id)
end

return M
