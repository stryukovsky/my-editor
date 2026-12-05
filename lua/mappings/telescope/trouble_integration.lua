local trouble_source = require "trouble.sources.telescope"
local trouble_api = require "trouble"
local action_state = require "telescope.actions.state"
local actions = require "telescope.actions"
local close_trouble_succeeded =
  require "moonshine.utils.close_trouble_succeeded"
local ui_prevent_mess = require "moonshine.utils.ui_prevent_mess"
local window_has_file = require "moonshine.utils.window_has_file"
local pending_handoff

---@return string|nil, integer, integer
local function selection_location(selection)
  local filename = selection.path or selection.filename or selection.value
  if selection.filename and selection.cwd and not selection.path then
    filename = selection.cwd .. "/" .. selection.filename
  end
  if type(filename) ~= "string" or filename == "" then
    return nil, 1, 0
  end

  local line, col = 1, 0
  if selection.pos then
    line = selection.pos[1] or 1
    col = selection.pos[2] or 0
  elseif selection.lnum then
    line = selection.lnum
    -- Telescope col is 1-based; nvim_win_set_cursor is (1,0)-indexed.
    col = selection.col and math.max(selection.col - 1, 0) or 0
  end
  return filename, line, col
end

-- No terminal check: if `:e` works, the window is a usable editor.
---@return boolean
local function edit_selection(selection)
  local filename, line, col = selection_location(selection)
  if not filename then
    return false
  end

  local win = vim.api.nvim_get_current_win()
  local ok = pcall(vim.cmd.edit, vim.fn.fnameescape(filename))
  if not ok then
    return false
  end
  if not window_has_file(win, filename) then
    return false
  end
  pcall(vim.api.nvim_win_set_cursor, win, { line, col })
  return true
end

local function telescope_items_as_trouble_items(picker)
  local items = {}
  -- picked items take precedence
  if #picker:get_multi_selection() > 0 then
    for _, item in ipairs(picker:get_multi_selection()) do
      table.insert(items, trouble_source.item(item))
    end
  else
    for item in picker.manager:iter() do
      table.insert(items, trouble_source.item(item))
    end
  end
  return items
end

---@param item trouble.Item|nil
---@param wanted trouble.Item|nil
---@return boolean
local function same_item(item, wanted)
  if not item or not wanted then
    return false
  end
  if item.filename ~= wanted.filename then
    return false
  end
  local a, b = item.pos or { 1, 0 }, wanted.pos or { 1, 0 }
  return a[1] == b[1] and a[2] == b[2]
end

-- Set Trouble's current item via that window's cursor. Does not focus Trouble.
local function select_picker_item(view, wanted)
  if not view or not wanted then
    return
  end
  local win = view.win and view.win.win
  if not win or not vim.api.nvim_win_is_valid(win) then
    return
  end
  for row, loc in pairs(view.renderer._locations) do
    if loc.item and loc.first_line and same_item(loc.item, wanted) then
      vim.wo[win].cursorline = true
      vim.api.nvim_win_set_cursor(win, { row, 0 })
      return
    end
  end
end

-- this outer function is kinda builder, depending on mode of trouble items to be shown when telescope window is closed
return function(mode)
  -- this inner function is default telescope fn with bufnr arg for creating a telescope window
  return function(bufnr)
    local picker = action_state.get_current_picker(bufnr)
    if not picker then
      return
    end
    local selection = action_state.get_selected_entry()
    if not selection then
      return
    end
    local count = picker.manager:num_results()
    if count > 0 then
      if not close_trouble_succeeded() then
        return
      end
      -- A later transfer owns completion even if opening its file fails.
      pending_handoff = nil
      local items = telescope_items_as_trouble_items(picker)
      local max_items = #items
      local grep
      local pattern, query
      local it_is_grep = false
      if mode == "ripgrep_results" then
        it_is_grep = true
        -- Snapshot prompt state before closing the picker; wait() runs later.
        pattern = action_state.get_current_line()
        query = picker:_get_prompt()
        grep = require "integrations.trouble.sources.ripgrep_results"
        grep.items = items
      else
        trouble_source.items = items
      end
      local wanted = trouble_source.item(selection)

      ui_prevent_mess()
      actions.close(bufnr)
      if not edit_selection(selection) then
        return
      end

      local sort_disabler = 0
      ---@diagnostic disable-next-line: missing-fields
      local trouble_view = trouble_api.open {
        focus = false,
        mode = mode,
        -- A fresh view gives every transfer its own first-render readiness.
        new = true,
        max_items = max_items,
        follow = false,
        restore = false,
        sorters = {},
        sort = function(_)
          sort_disabler = sort_disabler + 1
          return sort_disabler
        end,
      }
      if trouble_view then
        local handoff = {}
        -- wait() only waits for first render;
        -- the token cancels superseded completions.
        pending_handoff = handoff
        trouble_view:wait(function()
          if pending_handoff ~= handoff then
            return
          end
          pending_handoff = nil
          local win = trouble_view.win and trouble_view.win.win
          if
            not trouble_view:is_open()
            or not win
            or not vim.api.nvim_win_is_valid(win)
          then
            return
          end
          select_picker_item(trouble_view, wanted)
          if it_is_grep then
            grep.attach(trouble_view, pattern, query)
          end
        end)
      end
    end
  end
end
