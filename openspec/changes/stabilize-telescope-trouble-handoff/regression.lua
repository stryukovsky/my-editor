-- Run from the repository root:
-- nvim --clean --headless -l openspec/changes/stabilize-telescope-trouble-handoff/regression.lua
local root = vim.fn.getcwd()
vim.opt.runtimepath:append(root)
vim.opt.runtimepath:append(root .. "/moonshine.nvim/utils")
vim.opt.runtimepath:append(root .. "/data/lazy/trouble.nvim")
vim.o.hidden = true

local function equal(actual, expected, message)
  assert(vim.deep_equal(actual, expected), (message or "unexpected value") .. ": " .. vim.inspect(actual))
end

local dir = "/tmp/opencode/ui-handoff-" .. vim.fn.getpid()
vim.fn.mkdir(dir, "p")
local file = dir .. "/with spaces.lua"
vim.fn.writefile({ "first line", "second line", "third line" }, file)
local editor = vim.api.nvim_get_current_win()
vim.cmd "vsplit"
local other = vim.api.nvim_get_current_win()
vim.api.nvim_set_current_win(editor)

local deferred = {}
local original_defer = vim.defer_fn
vim.defer_fn = function(fn)
  deferred[#deferred + 1] = fn
end

-- Keep real file edits and window events. Control first-render completion explicitly.
local current_picker, selection, query
local source = require "trouble.sources.telescope"
local views, attachments = {}, {}
local grep = {
  attach = function(view, pattern, prompt)
    attachments[#attachments + 1] = { view, pattern, prompt }
  end,
}
package.loaded["integrations.trouble.sources.ripgrep_results"] = grep
package.loaded["moonshine.utils.close_trouble_succeeded"] = function()
  return true
end
package.loaded["moonshine.utils.ui_prevent_mess"] = function() end
package.loaded["telescope.actions.state"] = {
  get_current_picker = function() return current_picker end,
  get_selected_entry = function() return selection end,
  get_current_line = function() return query end,
}
package.loaded["telescope.actions"] = {
  close = function() vim.api.nvim_set_current_win(editor) end,
}
local setup
package.loaded.trouble = {
  setup = function(opts) setup = opts end,
  open = function(opts)
    equal(opts.new, true, "each transfer needs fresh readiness")
    equal(opts.focus, false, "Trouble must not steal focus")
    equal(opts.follow, false)
    equal(opts.restore, false)
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "header", "first", "second", "third" })
    local win = vim.api.nvim_open_win(buf, false, { split = "below", height = 4, win = editor })
    local view = {
      win = { win = win },
      renderer = { _locations = {} },
      opts = opts,
    }
    local items = opts.mode == "ripgrep_results" and grep.items or source.items
    for i, item in ipairs(items) do
      view.renderer._locations[i + 1] = { item = item, first_line = true }
    end
    function view:is_open() return vim.api.nvim_win_is_valid(win) end
    function view:wait(fn) self.complete = fn end
    views[#views + 1] = view
    return view
  end,
}
local transfer = require "mappings.telescope.trouble_integration"
local first = { filename = file, lnum = 1, col = 1 }
local second = { filename = file, lnum = 2, col = 4 }
local third = { filename = file, lnum = 3, col = 2 }
local function picker(items, multi, focused)
  selection, query = focused or second, "second"
  current_picker = {
    get_multi_selection = function() return multi or {} end,
    _get_prompt = function() return "effective query" end,
    manager = {
      num_results = function() return #items end,
      iter = function()
        local index = 0
        return function()
          index = index + 1
          return items[index]
        end
      end,
    },
  }
end
local function start(mode)
  transfer(mode)(1)
  return views[#views]
end

for _, mode in ipairs { "telescope_files", "file_results", "global_results", "ripgrep_results" } do
  picker({ first, second, third })
  local view = start(mode)
  equal(vim.api.nvim_win_get_cursor(editor), { 2, 3 }, mode .. " editor position")
  equal(vim.api.nvim_win_get_cursor(view.win.win), { 1, 0 }, "must wait for render")
  vim.api.nvim_set_current_win(other)
  view.complete()
  equal(vim.api.nvim_get_current_win(), other, "completion changed focus")
  equal(vim.api.nvim_win_get_cursor(view.win.win), { 3, 0 }, "selected row")
  equal(vim.wo[view.win.win].cursorline, true)
end
equal(#attachments, 1)
equal(attachments[1][2], "second")
equal(attachments[1][3], "effective query")

picker({ first, second })
local closed = start("ripgrep_results")
vim.api.nvim_win_close(closed.win.win, true)
closed.complete()
equal(#attachments, 1, "closed view attached actions")

picker({ first, second })
local stale = start("ripgrep_results")
picker({ first, third }, nil, third)
local latest = start("ripgrep_results")
stale.complete()
equal(#attachments, 1, "superseded view attached actions")
latest.complete()
latest.complete()
equal(#attachments, 2, "attachment must run once")
equal(vim.api.nvim_win_get_cursor(latest.win.win), { 3, 0 })

picker({ first, second, third }, { third, first }, third)
local multi = start("file_results")
equal(source.items[1].pos, { 3, 1 }, "multiselection order")
equal(source.items[2].pos, { 1, 0 })
multi.complete()
equal(vim.api.nvim_win_get_cursor(multi.win.win), { 2, 0 })
picker({ first, second }, { first })
local absent = start("file_results")
absent.complete()
equal(vim.api.nvim_win_get_cursor(absent.win.win), { 1, 0 }, "absent selection must not match")

local before = #views
picker({}, nil, nil)
selection = nil
start("file_results")
equal(#views, before, "empty selection opened Trouble")
picker({ first, second })
local failed = start("ripgrep_results")
picker({ first }, nil, { filename = dir, lnum = 1 })
local original_edit = vim.cmd.edit
vim.cmd.edit = function() error("controlled edit failure") end
start("file_results")
vim.cmd.edit = original_edit
equal(#views, before + 1, "failed edit opened Trouble")
failed.complete()
equal(#attachments, 2, "failed successor retained old completion")

-- A BufEnter handler may change focus before :edit returns.
vim.api.nvim_win_set_buf(editor, vim.api.nvim_create_buf(false, true))
local redirect = vim.api.nvim_create_autocmd("BufEnter", {
  once = true,
  callback = function() vim.api.nvim_set_current_win(other) end,
})
picker({ first, second })
local redirected = start("file_results")
equal(vim.api.nvim_win_get_cursor(editor), { 2, 3 }, "edit cursor targeted wrong window")
redirected.complete()
pcall(vim.api.nvim_del_autocmd, redirect)
for _, view in ipairs(views) do
  if view:is_open() then
    vim.api.nvim_win_close(view.win.win, true)
  end
end

-- Exercise the real shared Trouble Enter action without loading unrelated sources.
package.loaded["integrations.trouble"] = { setup = function() end }
dofile(root .. "/lua/configs/trouble.lua")
local jump = setup.keys["<cr>"]
vim.api.nvim_set_current_win(editor)
vim.api.nvim_set_current_win(other)
jump({}, { item = { filename = file, pos = { 3, 2 } } })
equal(vim.api.nvim_win_get_cursor(editor), { 3, 2 }, "Enter position must be synchronous")
equal(#deferred, 0, "navigation must not schedule fixed delays")
local folded
jump({ fold = function(_, node) folded = node end }, { node = "group" })
equal(folded, "group")

-- If editing replaces the destination buffer, do not position that buffer.
vim.api.nvim_win_set_buf(editor, vim.api.nvim_create_buf(false, true))
local replacement = vim.api.nvim_create_buf(false, true)
vim.api.nvim_buf_set_lines(replacement, 0, -1, false, { "unrelated", "buffer", "contents" })
vim.api.nvim_set_current_win(editor)
vim.api.nvim_set_current_win(other)
vim.cmd.edit = function() vim.api.nvim_win_set_buf(editor, replacement) end
jump({}, { item = { filename = file, pos = { 3, 2 } } })
vim.cmd.edit = original_edit
equal(vim.api.nvim_win_get_cursor(editor), { 1, 0 }, "replaced destination received cursor")
vim.cmd "split"
local invalidated = vim.api.nvim_get_current_win()
vim.api.nvim_set_current_win(other)
vim.cmd.edit = function() vim.api.nvim_win_close(invalidated, true) end
jump({}, { item = { filename = file, pos = { 3, 2 } } })
vim.cmd.edit = original_edit
assert(not vim.api.nvim_win_is_valid(invalidated), "invalid destination test did not close window")

-- Neo-tree owns reveal. Only the current source request may finish focusing.
local commands, states, subscriptions = {}, {}, {}
local ready = true
local function state_for(name)
  states[name] = states[name] or { name = name }
  return states[name]
end
package.loaded["neo-tree"] = { ensure_config = function() end }
package.loaded["neo-tree.sources.manager"] = { get_state = state_for }
package.loaded["neo-tree.events"] = {
  AFTER_RENDER = "after_render",
  subscribe = function(handler) subscriptions[handler.id] = handler end,
  unsubscribe = function(handler) subscriptions[handler.id] = nil end,
}
package.loaded["neo-tree.command"] = {
  execute = function(opts)
    commands[#commands + 1] = opts
    local state = state_for(opts.source)
    state.winid = ready and editor or nil
    state.bufnr = ready and vim.api.nvim_win_get_buf(editor) or nil
  end,
}
local focus = require "moonshine.utils.focus_neotree"
for _, name in ipairs { "filesystem", "document_symbols", "simply_buffers", "git_status" } do
  local reveal = name == "filesystem" or name == "document_symbols"
  assert(focus(name, reveal, {}))
  equal(commands[#commands], { action = "focus", source = name, position = "left", reveal = reveal and name ~= "document_symbols" })
  if name == "document_symbols" then
    equal(state_for(name).dirty, true, "symbol requests must refresh the editor buffer")
  end
end
assert(focus("filesystem", true, { reveal_file = file, reveal_force_cwd = true }))
equal(commands[#commands].reveal_file, file)
equal(commands[#commands].reveal_force_cwd, true)
assert(focus("filesystem", false, {}))
equal(commands[#commands].reveal_file, nil)
equal(#deferred, 0, "Neo-tree must not schedule focus retries")
equal(next(subscriptions), nil, "ready source retained completion")

-- Exercise the actual filesystem mapping's disk-path validation.
local maps = {}
package.loaded["mappings.map"] = function(_, key, fn) maps[key] = fn end
package.loaded.neotest = {}
package.loaded["configs.oil"] = {}
package.loaded["mappings.close_telescope"] = function() return false end
package.loaded["moonshine.utils.is_normal_buffer"] = function() return true end
package.loaded["integrations.notify"] = {}
dofile(root .. "/lua/mappings/ui-components.lua")
vim.api.nvim_set_current_win(editor)
vim.api.nvim_win_set_buf(editor, vim.fn.bufnr(file))
maps["<F13>"]()
equal(commands[#commands].reveal_file, file)
equal(commands[#commands].reveal_force_cwd, true)
local missing = vim.api.nvim_create_buf(true, false)
vim.api.nvim_buf_set_name(missing, dir .. "/missing.lua")
vim.api.nvim_win_set_buf(editor, missing)
maps["<F13>"]()
equal(commands[#commands].reveal, false, "missing file requested reveal")
equal(commands[#commands].reveal_file, nil)
vim.api.nvim_win_set_buf(editor, vim.api.nvim_create_buf(false, true))
maps["<F13>"]()
equal(commands[#commands].reveal, false, "unnamed buffer requested reveal")
equal(commands[#commands].reveal_file, nil)

ready = false
vim.api.nvim_set_current_win(editor)
assert(focus("document_symbols", true, {}))
local handler = subscriptions["moonshine.focus_neotree"]
handler.handler(state_for("git_status"))
assert(next(subscriptions), "unrelated render completed request")
local symbols = state_for("document_symbols")
symbols.winid, symbols.bufnr = other, vim.api.nvim_win_get_buf(other)
handler.handler(symbols)
equal(vim.api.nvim_get_current_win(), other, "delayed render failed to focus")
equal(next(subscriptions), nil)
vim.api.nvim_set_current_win(editor)
assert(focus("filesystem", true, {}))
local old = subscriptions["moonshine.focus_neotree"]
assert(focus("git_status", false, {}))
old.handler(state_for("filesystem"))
assert(subscriptions["moonshine.focus_neotree"] ~= old, "stale render replaced request")
vim.api.nvim_set_current_win(other)
equal(next(subscriptions), nil, "window navigation retained completion")
local after_navigation = vim.api.nvim_get_current_win()
state_for("git_status").winid = editor
state_for("git_status").bufnr = vim.api.nvim_win_get_buf(editor)
old.handler(state_for("filesystem"))
equal(vim.api.nvim_get_current_win(), after_navigation, "stale render stole focus")
assert(focus("document_symbols", true, {}))
vim.cmd "tabnew"
equal(next(subscriptions), nil, "tab navigation retained completion")
vim.cmd "tabclose"
vim.cmd "split"
local panel = vim.api.nvim_get_current_win()
vim.api.nvim_set_current_win(other)
assert(focus("git_status", false, {}))
state_for("git_status").winid = panel
state_for("git_status").bufnr = vim.api.nvim_win_get_buf(panel)
vim.api.nvim_win_close(panel, true)
equal(next(subscriptions), nil, "target panel closure retained completion")
assert(focus("git_status", false, {}))
local close_win = vim.api.nvim_get_current_win()
vim.cmd "split"
-- The split's WinEnter already cancels the previous request.
equal(next(subscriptions), nil)
vim.api.nvim_set_current_win(close_win)
assert(focus("git_status", false, {}))
vim.api.nvim_win_close(close_win, true)
equal(next(subscriptions), nil, "origin closure retained completion")
package.loaded["neo-tree.command"].execute = function() error("controlled command failure") end
equal(focus("git_status", false, {}), false, "command failure must be contained")
equal(next(subscriptions), nil, "failed command retained completion")
vim.defer_fn = original_defer

vim.fn.delete(file)
vim.fn.delete(dir, "d")
print("PASS: deterministic handoff, editor cursor, and Neo-tree command regressions")
