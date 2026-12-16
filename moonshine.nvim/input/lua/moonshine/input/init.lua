local M = {}
local map = require "mappings.map"
local borders = require "moonshine.borders"

local MODE_TO_LUALINE = {
  n = "normal",
  i = "insert",
  v = "visual",
  V = "visual",
  ["\22"] = "visual",
  s = "visual",
  S = "visual",
  ["\19"] = "visual",
  r = "replace",
  R = "replace",
  c = "command",
  t = "terminal",
}

local MODE_LABELS = {
  n = "NORMAL",
  i = "INSERT",
  v = "VISUAL",
  V = "V-LINE",
  ["\22"] = "V-BLOCK",
  s = "SELECT",
  S = "S-LINE",
  ["\19"] = "S-BLOCK",
  r = "REPLACE",
  R = "REPLACE",
  c = "COMMAND",
  t = "TERMINAL",
}

---@param text string
---@return integer
local function display_width(text)
  return vim.fn.strdisplaywidth(text)
end

local function one_line(lines)
  local text = table.concat(lines, " "):gsub("\r\n", " ")
  return (text:gsub("[\r\n\v\f]", " "))
end

-- `opts.virtual_text_mode`. Slash search is the only value for now.
local VIRTUAL_TEXT_SLASH_SEARCH = "slash_search"
local VIRT_NS = vim.api.nvim_create_namespace "input_float_virtual_text"

---`found: N` inline, so it stays beside the text in insert mode.
---@param buf integer
---@param line string
---@param count integer
---@param capped boolean
local function show_slash_count(buf, line, count, capped)
  local label = " found: " .. count .. (capped and "+" or "")
  vim.api.nvim_buf_set_extmark(buf, VIRT_NS, 0, #line, {
    id = 1,
    virt_text = { { label, "Comment" } },
    virt_text_pos = "inline",
    right_gravity = true,
  })
end

---@param buf integer
local function clear_slash_count(buf)
  pcall(vim.api.nvim_buf_del_extmark, buf, VIRT_NS, 1)
end

---Sync InputFloatMode from lualine mode colors (same source as highlight.lua CursorLineNr).
local function sync_mode_hl()
  local mode_name = MODE_TO_LUALINE[vim.fn.mode()] or "normal"
  local hl_data = vim.api.nvim_get_hl(0, { name = "lualine_a_" .. mode_name })
  if hl_data and hl_data.bg then
    vim.api.nvim_set_hl(0, "InputFloatMode", {
      bg = hl_data.bg,
      fg = hl_data.fg or "NONE",
      bold = true,
    })
  else
    vim.api.nvim_set_hl(0, "InputFloatMode", { link = "Title", bold = true })
  end
end

---@param prompt string
---@return [string, string][]
local function mode_title(prompt)
  sync_mode_hl()
  local label = MODE_LABELS[vim.fn.mode()] or vim.fn.mode():upper()
  return {
    { " " .. label .. " ", "InputFloatMode" },
    { " " .. prompt .. " ", "FloatTitle" },
  }
end

---Esc in insert leaves insert. Esc/q in normal cancel.
---@param buf integer
---@param opts { submit: fun(), cancel: fun(), submit_modes?: string|string[], multiline?: boolean }
function M.bind_float_keys(buf, opts)
  pcall(vim.keymap.del, "i", "<Esc>", { buffer = buf })
  map("i", "<Esc>", function()
    vim.cmd "stopinsert"
  end, { buffer = buf, nowait = true })
  map("n", "<Esc>", opts.cancel, { buffer = buf, nowait = true })
  map("n", "q", opts.cancel, { buffer = buf, nowait = true })
  map(
    opts.multiline and "n" or opts.submit_modes or { "i", "n" },
    "<CR>",
    opts.submit,
    { buffer = buf, nowait = true }
  )
  if opts.multiline then
    map({ "i", "n", "s" }, "<C-s>", opts.submit, { buffer = buf, nowait = true, desc = "Submit input" })
  else
    for _, key in ipairs { "o", "O" } do
      map("n", key, "i", { buffer = buf, nowait = true })
    end
  end
end

---Restore editor mode captured before the float opened.
---@param mode string from nvim_get_mode().mode
local function restore_mode(mode)
  if mode:find "^[i]" then
    vim.cmd "startinsert"
  elseif mode:sub(1, 1) == "R" then
    vim.cmd "startreplace"
  elseif mode:find "^[vV\22]" then
    pcall(vim.cmd.normal, { args = { "gv" }, bang = true })
  else
    -- normal / operator-pending / etc.
    if vim.fn.mode():find "^[iR]" then
      vim.cmd "stopinsert"
    end
  end
end

function M.setup()
  ---Float input. `opts.on_input(value)` runs on each edit, before confirm.
  ---A nonempty `opts.filetype` enables native completion and FileType hooks.
  ---`opts.cwd` supplies Git context.
  ---`opts.multiline` lets Enter insert a newline in insert mode. Ctrl-S submits.
  ---With `opts.virtual_text_mode = "slash_search"`, `on_input` may return a match
  ---count and a boolean indicating that it was capped. The float shows it inline.
  ---@param opts? { prompt?: string, default?: string, filetype?: string, cwd?: string, on_input?: function, virtual_text_mode?: string, multiline?: boolean }
  ---@param on_confirm? fun(value: string|nil)
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.ui.input = function(opts, on_confirm)
    opts = opts or {}
    on_confirm = on_confirm or function() end
    -- Capture before opening the float / startinsert.
    local prev_mode = vim.api.nvim_get_mode().mode
    local prev_win = vim.api.nvim_get_current_win()
    local prev_view = vim.fn.winsaveview()
    local prompt = opts.prompt or "Input"
    local default = opts.default == nil and "" or tostring(opts.default)
    local multiline = opts.multiline == true
    local lines = multiline and vim.split(default, "\n", { plain = true }) or { one_line { default } }
    local filetype = opts.filetype or ""
    vim.validate("filetype", filetype, "string")
    local completion = filetype ~= ""
    local cwd = opts.cwd or vim.fn.getcwd()
    local max_width = math.max(1, vim.o.columns - 4)
    local preferred = math.floor(vim.o.columns * 0.6)
    local width = math.max(preferred, 72)
    for _, line in ipairs(lines) do
      width = math.max(width, display_width(line) + 8)
    end
    width = math.min(max_width, width)
    local function float_height(line_count)
      return math.min(line_count, math.max(1, vim.o.lines - vim.o.cmdheight - 2))
    end
    local height = float_height(#lines)
    local function float_row(content_height)
      return math.max(0, math.floor((vim.o.lines - vim.o.cmdheight - content_height) / 2))
    end
    local row = multiline and float_row(height) or math.floor((vim.o.lines - height) / 2)
    local col = math.floor((vim.o.columns - width) / 2)
    local buffer = vim.api.nvim_create_buf(false, true)
    local completed = false
    local mode_autocmd ---@type integer?
    local resize_autocmd ---@type integer?

    vim.bo[buffer].bufhidden = "wipe"
    vim.bo[buffer].buftype = "nofile"
    vim.bo[buffer].swapfile = false
    -- Native completion respects this flag on InsertEnter.
    vim.b[buffer].input_completion = completion
    vim.b[buffer].completion = completion
    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)

    -- Enter only after the scratch buffer is attached. WinEnter handlers must
    -- not see the source terminal and add a winbar to this one-line float.
    local window = vim.api.nvim_open_win(buffer, false, {
      relative = "editor",
      width = width,
      height = height,
      row = row,
      col = col,
      style = "minimal",
      border = borders.float(),
      title = mode_title(prompt),
      title_pos = "center",
      zindex = 60,
    })
    vim.api.nvim_set_current_win(window)

    if multiline then
      local function resize()
        if not vim.api.nvim_win_is_valid(window) then
          return
        end
        local new_height = float_height(vim.api.nvim_buf_line_count(buffer))
        local new_row = float_row(new_height)
        if new_height ~= height or new_row ~= row then
          height, row = new_height, new_row
          vim.api.nvim_win_set_config(window, { relative = "editor", height = height, row = row, col = col })
        end
      end
      vim.api.nvim_buf_attach(buffer, false, {
        on_lines = function(_, _, _, _, old_end, new_end)
          if old_end ~= new_end then
            vim.schedule(resize)
          end
        end,
      })
      resize_autocmd = vim.api.nvim_create_autocmd("VimResized", { callback = resize })
    end

    local function refresh_title()
      if not vim.api.nvim_win_is_valid(window) then
        return
      end
      vim.api.nvim_win_set_config(window, {
        title = mode_title(prompt),
        title_pos = "center",
      })
    end

    mode_autocmd = vim.api.nvim_create_autocmd("ModeChanged", {
      callback = refresh_title,
    })

    local function restore_prev_win()
      if
        vim.api.nvim_win_is_valid(prev_win)
        and vim.api.nvim_get_current_win() ~= prev_win
      then
        pcall(vim.api.nvim_set_current_win, prev_win)
      end
    end

    local function finish(value)
      if completed then
        return
      end
      completed = true

      if mode_autocmd then
        pcall(vim.api.nvim_del_autocmd, mode_autocmd)
        mode_autocmd = nil
      end
      if resize_autocmd then
        vim.api.nvim_del_autocmd(resize_autocmd)
      end

      if vim.api.nvim_win_is_valid(window) then
        vim.api.nvim_win_close(window, true)
      end
      restore_prev_win()

      vim.schedule(function()
        restore_prev_win()
        local function restore_view()
          if not vim.api.nvim_win_is_valid(prev_win) then
            return
          end
          pcall(vim.api.nvim_win_call, prev_win, function()
            vim.fn.winrestview(prev_view)
          end)
        end
        -- stopinsert shifts the cursor one column later, on InsertLeave.
        -- Restore the view there, then confirm. A pending InsertLeave must not
        -- run after on_confirm, or it puts the cursor back and drops the jump.
        local function deliver()
          restore_view()
          on_confirm(value)
        end
        if vim.fn.mode():find "^[iR]" and not prev_mode:find "^[iR]" then
          vim.api.nvim_create_autocmd("InsertLeave", {
            once = true,
            callback = function()
              vim.schedule(deliver)
            end,
          })
          restore_mode(prev_mode)
        else
          restore_mode(prev_mode)
          vim.schedule(deliver)
        end
      end)
    end

    local cancel = function()
      finish(nil)
    end

    -- Leaving the float (click away, :wincmd, etc.) cancels input.
    vim.api.nvim_create_autocmd({ "BufLeave", "WinLeave" }, {
      buffer = buffer,
      callback = cancel,
    })

    vim.api.nvim_create_autocmd("WinClosed", {
      pattern = tostring(window),
      once = true,
      callback = cancel,
    })

    if not multiline then
      vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "TextChangedP" }, {
        buffer = buffer,
        callback = function()
          if completed then
            return
          end
          local current = vim.api.nvim_buf_get_lines(buffer, 0, -1, false)
          local value = one_line(current)
          if #current == 1 and current[1] == value then
            return
          end
          local cursor = vim.api.nvim_win_get_cursor(window)
          local col = cursor[2]
          for i = 1, cursor[1] - 1 do
            col = col + #current[i] + 1
          end
          vim.api.nvim_buf_set_lines(buffer, 0, -1, false, { value })
          vim.api.nvim_win_set_cursor(window, { 1, math.min(col, #value) })
        end,
      })
    end

    local function input_value()
      if multiline then
        return table.concat(vim.api.nvim_buf_get_lines(buffer, 0, -1, false), "\n")
      end
      return one_line(vim.api.nvim_buf_get_lines(buffer, 0, -1, false))
    end

    M.bind_float_keys(buffer, {
      submit = function()
        finish(input_value())
      end,
      cancel = cancel,
      submit_modes = completion and "n" or { "i", "n" },
      multiline = multiline,
    })

    if completion then
      map({ "i", "s" }, "<CR>", function()
        if
          vim.fn.pumvisible() == 1
          and vim.fn.complete_info({ "selected" }).selected >= 0
        then
          return "<C-y>"
        end
        if multiline then
          return vim.fn.pumvisible() == 1 and "<C-e><CR>" or "<CR>"
        end
        vim.schedule(function()
          if not completed and vim.api.nvim_win_is_valid(window) then
            finish(input_value())
          end
        end)
        return vim.fn.pumvisible() == 1 and "<C-e>" or ""
      end, {
        buffer = buffer,
        expr = true,
        desc = multiline and "Accept completion or insert newline" or "Accept completion or submit input",
      })
      for key, direction in pairs { ["<Tab>"] = 1, ["<S-Tab>"] = -1 } do
        map({ "i", "s" }, key, function()
          if vim.snippet.active { direction = direction } then
            vim.schedule(function()
              vim.snippet.jump(direction)
            end)
            return ""
          end
          return key
        end, {
          buffer = buffer,
          expr = true,
          desc = "Jump input snippet placeholder",
        })
      end
      vim.bo[buffer].filetype = filetype
      -- Keep line breaks under the user's control.
      vim.bo[buffer].textwidth = 0
      vim.bo[buffer].formatoptions = ""
      if filetype == "gitcommit" then
        require("moonshine.input.completion").setup(buffer, cwd)
      end
    end

    local virtual_text_mode = opts.virtual_text_mode
    if
      virtual_text_mode == VIRTUAL_TEXT_SLASH_SEARCH
      and vim.api.nvim_win_is_valid(window)
    then
      -- Room to the right of the cursor so `found: N` is not scrolled off in insert.
      vim.wo[window].wrap = false
      vim.wo[window].sidescrolloff = 16
    end

    if type(opts.on_input) == "function" then
      vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
        buffer = buffer,
        callback = function()
          if completed then
            return
          end
          local ok, count, capped = pcall(opts.on_input, input_value())
          if
            multiline or virtual_text_mode ~= VIRTUAL_TEXT_SLASH_SEARCH
            or not vim.api.nvim_buf_is_valid(buffer)
          then
            return
          end
          if ok and type(count) == "number" then
            show_slash_count(buffer, vim.api.nvim_get_current_line(), count, capped == true)
          else
            clear_slash_count(buffer)
          end
        end,
      })
    end

    vim.cmd "startinsert"
    -- startinsert is async w.r.t. mode; refresh once insert is active.
    vim.schedule(refresh_title)
  end

  vim.input = vim.ui.input
end

return M
