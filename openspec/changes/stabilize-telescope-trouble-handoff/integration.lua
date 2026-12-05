-- Run from the repository root:
-- UI_HANDOFF_ALL=1 nvim --clean --headless -l openspec/changes/stabilize-telescope-trouble-handoff/integration.lua
local root = vim.fn.getcwd()
for _, path in ipairs {
  "",
  "data/lazy/trouble.nvim",
  "data/lazy/neo-tree.nvim",
  "data/lazy/nui.nvim",
  "data/lazy/plenary.nvim",
  "data/lazy/nvim-web-devicons",
  "moonshine.nvim/utils",
  "moonshine.nvim/buffers",
} do
  vim.opt.runtimepath:append(root .. "/" .. path)
end
vim.o.hidden = true
local api = vim.api
local dir = "/tmp/opencode/ui-handoff-integration-" .. vim.fn.getpid()
vim.fn.mkdir(dir, "p")
local file = dir .. "/example.lua"
vim.fn.writefile({ "local first = 1", "local second = 2", "return second" }, file)
vim.cmd.edit(file)
local editor = api.nvim_get_current_win()

-- Deadlines bound test execution only. Implementation has no readiness polling.
local function await(predicate, message)
  assert(vim.wait(3000, predicate, 10), message)
end

-- Exercise installed Trouble's first-render callback and ripgrep attachment.
package.loaded["mappings.map"] = function(...) require("langmapper").map(...) end
vim.opt.runtimepath:append(root .. "/data/lazy/langmapper.nvim")
package.loaded["moonshine.utils.close_trouble_succeeded"] = function()
  require("trouble").close()
  return true
end
package.loaded["moonshine.utils.ui_prevent_mess"] = function() end
local entry = { filename = file, lnum = 2, col = 7, text = "local second = 2" }
local rows = {
  { filename = file, lnum = 1, col = 7, text = "local first = 1" },
  entry,
}
package.loaded["telescope.actions.state"] = {
  get_current_picker = function()
    return {
      get_multi_selection = function() return {} end,
      _get_prompt = function() return "second" end,
      manager = {
        num_results = function() return #rows end,
        iter = function()
          local i = 0
          return function() i = i + 1; return rows[i] end
        end,
      },
    }
  end,
  get_selected_entry = function() return entry end,
  get_current_line = function() return "first|second" end,
}
package.loaded["telescope.actions"] = { close = function() end }
require("trouble").setup {
  modes = {
    file_results = { source = "telescope", format = "{text}", groups = {}, auto_refresh = false },
  },
}
local ripgrep = require "integrations.trouble.sources.ripgrep_results"
require("trouble.sources").register("ripgrep_results", ripgrep)
local transfer = require "mappings.telescope.trouble_integration"
for _, mode in ipairs { "file_results", "ripgrep_results" } do
  transfer(mode)(1)
  local view = require("trouble.view").get({ mode = mode })[1].view
  await(function() return not view.first_render:is_pending() end, "Trouble never rendered")
  assert(api.nvim_get_current_win() == editor, "Trouble stole focus")
  assert(view:at().item.pos[1] == 2, "Trouble did not select Telescope entry")
  assert(vim.deep_equal(api.nvim_win_get_cursor(editor), { 2, 6 }), "editor position changed")
  if mode == "ripgrep_results" then
    await(function() return view:flatten()[2].match_ranges ~= nil end, "ripgrep highlight never completed")
    assert(view:at().item.pos[1] == 2, "highlight render lost selection")
    local keys = {}
    for _, map in ipairs(api.nvim_buf_get_keymap(view.win.buf, "n")) do keys[map.lhs] = true end
    assert(keys.f and keys.r, "ripgrep actions missing")
  end
  view:close()
end

require("neo-tree").setup {
  sources = { "filesystem", "document_symbols", "simply_buffers", "git_status" },
  default_source = "filesystem",
  enable_git_status = false,
  enable_diagnostics = false,
  source_selector = { winbar = false },
  filesystem = { bind_to_cwd = false, use_libuv_file_watcher = false },
}
local focus = require "moonshine.utils.focus_neotree"
local manager = require "neo-tree.sources.manager"
local renders = {}
require("neo-tree.events").subscribe {
  event = "before_render",
  id = "handoff_test_trace",
  handler = function(state) renders[#renders + 1] = state.name end,
}
local sources = vim.env.UI_HANDOFF_ALL and { "filesystem", "document_symbols", "simply_buffers", "git_status" }
  or { vim.env.UI_HANDOFF_SOURCE or "filesystem" }
for _, source in ipairs(sources) do
  api.nvim_set_current_win(editor)
  local reveal = source == "filesystem" or source == "document_symbols"
  assert(focus(source, reveal, source == "filesystem" and { reveal_file = file, reveal_force_cwd = true } or {}))
  local state = manager.get_state(source)
  await(function() return state.tree ~= nil end, source .. " never rendered")
  assert(api.nvim_get_current_win() == state.winid, source .. " not focused: " .. vim.inspect {
    current = api.nvim_get_current_win(), target = state.winid, buffer = state.bufnr,
    displayed = state.winid and api.nvim_win_get_buf(state.winid),
    renders = renders,
  })
  if source == "filesystem" then
    assert(state.tree:get_node():get_id() == file, "filesystem did not reveal file")
  end
  api.nvim_set_current_win(editor)
  assert(focus(source, false, {}))
  assert(api.nvim_get_current_win() == state.winid, source .. " ready source not focused")
  manager.close(source)
end
vim.fn.delete(file)
vim.fn.delete(dir, "d")
print("PASS: installed Trouble readiness, ripgrep highlighting, and Neo-tree " .. table.concat(sources, ", "))
