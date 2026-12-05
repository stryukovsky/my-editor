-- Let Neo-tree reveal during navigation instead of retrying focus after UI updates.
local neotree_command = require "neo-tree.command"
local pending

return function(source, needs_reveal, opts)
  if pending then
    pending()
  end
  local cleanup
  local ok, err = pcall(function()
    require("neo-tree").ensure_config()
    local events = require "neo-tree.events"
    local state = require("neo-tree.sources.manager").get_state(source)
    -- Document symbols navigates the editor buffer, not a filesystem reveal path.
    -- Force fresh symbols without prompting to change cwd for files outside it.
    if source == "document_symbols" and needs_reveal then
      state.dirty = true
    end
    local origin = vim.api.nvim_get_current_win()
    local tab = vim.api.nvim_get_current_tabpage()
    local executing = true
    local group =
      vim.api.nvim_create_augroup("MoonshineNeotreeFocus", { clear = true })
    local handler =
      { event = events.AFTER_RENDER, id = "moonshine.focus_neotree" }
    cleanup = function()
      if pending ~= cleanup then
        return
      end
      pending = nil
      events.unsubscribe(handler)
      vim.api.nvim_del_augroup_by_id(group)
    end
    pending = cleanup
    local function complete()
      if pending ~= cleanup then
        return
      end
      if vim.api.nvim_get_current_tabpage() ~= tab then
        cleanup()
        return
      end
      local win = state.winid
      if
        not win
        or not vim.api.nvim_win_is_valid(win)
        or vim.api.nvim_win_get_buf(win) ~= state.bufnr
      then
        return
      end
      local current = vim.api.nvim_get_current_win()
      cleanup()
      if current == origin or current == win then
        vim.api.nvim_set_current_win(win)
      end
    end
    handler.handler = function(rendered)
      if rendered == state then
        complete()
      end
    end
    events.subscribe(handler)
    vim.api.nvim_create_autocmd({ "WinEnter", "TabLeave", "WinClosed" }, {
      group = group,
      callback = function(event)
        if executing then
          return
        end
        local current = vim.api.nvim_get_current_win()
        local closed = event.event == "WinClosed"
          and (
            tonumber(event.match) == origin
            or tonumber(event.match) == state.winid
          )
        if
          event.event == "TabLeave"
          or closed
          or (event.event == "WinEnter" and current ~= state.winid)
        then
          cleanup()
        end
      end,
    })
    neotree_command.execute(vim.tbl_extend("error", {
      action = "focus",
      source = source,
      position = "left",
      reveal = needs_reveal and source ~= "document_symbols",
    }, opts or {}))
    executing = false
    -- Existing sources (including an empty Git status panel) need no new render.
    complete()
  end)
  if not ok and cleanup then
    cleanup()
  end
  return ok, err
end
