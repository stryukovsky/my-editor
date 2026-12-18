local M = {}
local order = {}
local tab_orders = {}

local function get_order()
  if not vim.g.neovide then
    return order
  end
  local tab = vim.api.nvim_get_current_tabpage()
  tab_orders[tab] = tab_orders[tab] or {}
  return tab_orders[tab]
end

function M.refresh()
  require("lualine").refresh { place = { "tabline" } }
  if package.loaded["neo-tree"] then
    local manager = require "neo-tree.sources.manager"
    local state = manager.get_state "simply_buffers"
    if state and require("neo-tree.ui.renderer").window_exists(state) then
      require("neo-tree.sources.simply_buffers").navigate(state, state.path)
    end
  end
end

function M.list()
  local buffers, unpinned, seen = {}, {}, {}
  local function add(buf)
    if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buflisted and vim.bo[buf].buftype ~= "quickfix" then
      local group = M.is_pinned(buf) and buffers or unpinned
      group[#group + 1] = buf
      seen[buf] = true
    end
  end
  local active_order = get_order()
  for _, buf in ipairs(active_order) do
    add(buf)
  end
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if not seen[buf] then
      add(buf)
    end
  end
  vim.list_extend(buffers, unpinned)
  if vim.g.neovide then
    tab_orders[vim.api.nvim_get_current_tabpage()] = buffers
  else
    order = buffers
  end
  return buffers
end

function M.is_pinned(buf)
  return vim.api.nvim_buf_is_valid(buf) and vim.b[buf].buffer_pinned == true
end

function M.icon_prefix(buf)
  local prefix = M.is_pinned(buf) and " " or ""
  local bufhidden = vim.bo[buf].bufhidden
  if bufhidden == "wipe" or bufhidden == "delete" then
    prefix = prefix .. " "
  end
  return prefix
end

function M.toggle_pin(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  vim.b[buf].buffer_pinned = not M.is_pinned(buf)
  M.refresh()
end

function M.navigate(direction)
  local buffers = M.list()
  if #buffers == 0 then
    return
  end
  local index = 0
  for i, buf in ipairs(buffers) do
    if buf == vim.api.nvim_get_current_buf() then
      index = i
      break
    end
  end
  vim.api.nvim_set_current_buf(buffers[(index - 1 + direction * vim.v.count1) % #buffers + 1])
end

function M.move(direction)
  local buffers = M.list()
  for i, buf in ipairs(buffers) do
    if buf == vim.api.nvim_get_current_buf() then
      local first, last = i, i
      while first > 1 and M.is_pinned(buffers[first - 1]) == M.is_pinned(buf) do
        first = first - 1
      end
      while last < #buffers and M.is_pinned(buffers[last + 1]) == M.is_pinned(buf) do
        last = last + 1
      end
      local target = math.max(first, math.min(last, i + direction * vim.v.count1))
      table.remove(buffers, i)
      table.insert(buffers, target, buf)
      break
    end
  end
  M.refresh()
end

function M.pick()
  vim.ui.select(M.list(), {
    prompt = "Buffer",
    format_item = function(buf)
      local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":~:.")
      return M.icon_prefix(buf) .. (name ~= "" and name or "[No Name]")
    end,
  }, function(buf)
    if buf and vim.api.nvim_buf_is_valid(buf) then
      vim.api.nvim_set_current_buf(buf)
    end
  end)
end

--- Force-close a buffer without closing its windows.
function M.close_buffer(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  if type(buf) ~= "number" or not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  local replacement
  local buffers = M.list()
  for i, candidate in ipairs(buffers) do
    if candidate == buf then
      replacement = buffers[i - 1] or buffers[i + 1]
      break
    end
  end
  if not replacement and buffers[1] ~= buf then
    replacement = buffers[1]
  end
  local workspaces = vim.g.neovide and require "moonshine.projects.workspaces" or nil
  local shared = workspaces and workspaces.shared(buf)
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    if not workspaces or vim.api.nvim_win_get_tabpage(win) == vim.api.nvim_get_current_tabpage() then
      replacement = replacement or vim.api.nvim_create_buf(true, false)
      vim.api.nvim_win_set_buf(win, replacement)
    end
  end
  -- Switching the last window away can already wipe the buffer.
  if vim.api.nvim_buf_is_valid(buf) then
    if shared then
      workspaces.remove(buf)
    else
      vim.api.nvim_buf_delete(buf, { force = true })
    end
  end
  M.refresh()
end

function M.close_buffers(buffers)
  for _, buf in pairs(buffers or {}) do
    M.close_buffer(buf)
  end
end

--- Keep the current buffer, terminals, pinned buffers, and unsaved changes.
function M.close_unprotected()
  local buffers = {}
  for _, buf in ipairs(M.list()) do
    if buf ~= vim.api.nvim_get_current_buf() and not M.is_pinned(buf) and vim.bo[buf].buftype ~= "terminal" and not vim.bo[buf].modified then
      buffers[#buffers + 1] = buf
    end
  end
  M.close_buffers(buffers)
  local message = #buffers == 0 and "Nothing to close" or ("Closed %d buffer%s"):format(#buffers, #buffers == 1 and "" or "s")
  require("integrations.notify").send("Buffers", message, vim.log.levels.INFO)
end

--- Reuse lualine's renderer, with the same ordering as navigation shortcuts.
function M.component()
  local base = require "lualine.components.buffers"
  local component = base:extend()
  function component:init(options)
    options.component_name = "buffers"
    base.init(self, options)
  end
  function component:new_buffer(bufnr, buf_index)
    local buffer = base.new_buffer(self, bufnr, buf_index)
    if buffer.buftype == "terminal" then
      buffer.name = function(self)
        return vim.fn.fnamemodify(self.file, ":t")
      end
    end
    return buffer
  end
  function component:buffers()
    local buffers = {}
    base.bufpos2nr = M.list()
    local current = vim.api.nvim_get_current_buf()
    if vim.tbl_contains(base.bufpos2nr, current) then
      self.last_buffer = current
    end
    -- Lualine otherwise appends the focused unlisted buffer to the tabline.
    local anchor = vim.tbl_contains(base.bufpos2nr, self.last_buffer) and self.last_buffer or base.bufpos2nr[1]
    for i, buf in ipairs(base.bufpos2nr) do
      buffers[i] = self:new_buffer(buf, i)
      buffers[i].is_current = function()
        return buf == anchor
      end
    end
    return buffers
  end
  function component:update_status()
    if #M.list() == 0 then
      return ""
    end
    return base.update_status(self)
  end
  return component
end

return M
