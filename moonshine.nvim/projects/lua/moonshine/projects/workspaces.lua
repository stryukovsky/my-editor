local M = {}
local tabs = {}
local switching = false

local function current()
  local tab = vim.api.nvim_get_current_tabpage()
  tabs[tab] = tabs[tab] or {}
  return tabs[tab]
end

local function capture()
  local owned = current()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].buflisted then
      owned[buf] = true
    end
  end
end

local function activate()
  switching = true
  local owned = current()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    vim.bo[buf].buflisted = owned[buf] == true
  end
  switching = false
end

function M.shared(buf)
  local tab = vim.api.nvim_get_current_tabpage()
  for other, owned in pairs(tabs) do
    if other ~= tab and vim.api.nvim_tabpage_is_valid(other) and owned[buf] then
      return true
    end
  end
  return false
end

function M.remove(buf)
  current()[buf] = nil
  vim.bo[buf].buflisted = false
end

function M.new(path)
  path = path or vim.fn.getcwd()
  vim.cmd "tabnew"
  vim.api.nvim_cmd({ cmd = "tcd", args = { path } }, {})
  vim.t.project_path = path
end

function M.navigate(direction)
  local count = #vim.api.nvim_list_tabpages()
  vim.cmd.tabnext((vim.fn.tabpagenr() - 1 + direction) % count + 1)
end

function M.close()
  capture()
  for buf in pairs(current()) do
    if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].modified and not M.shared(buf) then
      require("integrations.notify").send("Tabs", "Save or discard this tab's modified buffers before closing", vim.log.levels.WARN)
      return
    end
  end
  if #vim.api.nvim_list_tabpages() == 1 then
    vim.cmd "confirm qall"
    return
  end
  local owned = current()
  local exclusive = {}
  for buf in pairs(owned) do
    if not M.shared(buf) then
      exclusive[#exclusive + 1] = buf
    end
  end
  vim.cmd "tabclose"
  for _, buf in ipairs(exclusive) do
    if vim.api.nvim_buf_is_valid(buf) then
      vim.api.nvim_buf_delete(buf, { force = true })
    end
  end
end

function M.find(path)
  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    local cwd = vim.fn.getcwd(-1, vim.api.nvim_tabpage_get_number(tab))
    if require("moonshine.projects").normalize(cwd) == path then
      return { id = tab, cwd = cwd }
    end
  end
end

function M.setup()
  capture()
  local group = vim.api.nvim_create_augroup("NeovideWorkspaces", { clear = true })
  vim.api.nvim_create_autocmd("TabLeave", { group = group, callback = capture })
  vim.api.nvim_create_autocmd("TabEnter", { group = group, callback = activate })
  vim.api.nvim_create_autocmd("TabNewEntered", {
    group = group,
    callback = function()
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        local buf = vim.api.nvim_win_get_buf(win)
        if vim.bo[buf].buftype == "" or vim.bo[buf].buftype == "terminal" then
          current()[buf] = true
          vim.bo[buf].buflisted = true
        end
      end
    end,
  })
  vim.api.nvim_create_autocmd({ "BufEnter", "BufAdd" }, {
    group = group,
    callback = function(event)
      if not switching then
        local kind = vim.bo[event.buf].buftype
        if vim.bo[event.buf].buflisted or (event.event == "BufEnter" and (kind == "" or kind == "terminal")) then
          current()[event.buf] = true
          vim.bo[event.buf].buflisted = true
        end
      end
    end,
  })
  vim.api.nvim_create_autocmd("BufDelete", {
    group = group,
    callback = function(event)
      if not switching then
        current()[event.buf] = nil
      end
    end,
  })
  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    callback = function(event)
      for _, owned in pairs(tabs) do
        owned[event.buf] = nil
      end
    end,
  })
  vim.api.nvim_create_autocmd("TabClosed", {
    group = group,
    callback = function()
      for tab in pairs(tabs) do
        if not vim.api.nvim_tabpage_is_valid(tab) then
          tabs[tab] = nil
        end
      end
    end,
  })
end

return M
