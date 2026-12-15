-- nvim --headless -u NONE -l moonshine.nvim/projects/tests/workspaces.lua
vim.opt.rtp:append(vim.fn.getcwd() .. "/moonshine.nvim/projects")
vim.opt.rtp:append(vim.fn.getcwd() .. "/moonshine.nvim/buffers")
vim.opt.rtp:append(vim.fn.getcwd() .. "/moonshine.nvim/utils")
vim.opt.rtp:append(vim.fn.getcwd())
vim.g.neovide = true
vim.env.TERM = "xterm-kitty" -- Neovide must win over the inherited environment.
vim.o.hidden = true
local messages = {}
package.loaded["integrations.notify"] = {
  send = function(_, message)
    messages[#messages + 1] = message
  end,
}
package.loaded.lualine = { refresh = function() end }
local workspaces = require "moonshine.projects.workspaces"
local tabs = require "moonshine.projects.tabs"
local buffers = require "moonshine.buffers"
workspaces.setup()
local first = vim.api.nvim_get_current_tabpage()
local root = vim.fn.getcwd()
vim.cmd "file first-project"
local a = vim.api.nvim_get_current_buf()
vim.cmd "enew"
vim.cmd "file first-hidden"
local hidden = vim.api.nvim_get_current_buf()
assert(tabs.open_at "/tmp/opencode")
local second = vim.api.nvim_get_current_tabpage()
local b = vim.api.nvim_get_current_buf()
assert(vim.fn.getcwd() == "/tmp/opencode", "new tab cwd")
assert(not vim.bo[a].buflisted and not vim.bo[hidden].buflisted, "first tab buffers leaked")
assert(vim.deep_equal(buffers.list(), { b }), "new tab buffer list")
vim.cmd "bprevious"
assert(vim.api.nvim_get_current_buf() == b, "builtin buffer navigation leaked")
workspaces.navigate(-1)
assert(vim.api.nvim_get_current_tabpage() == first)
assert(vim.fn.getcwd() == root, "first tab cwd lost")
assert(vim.bo[a].buflisted and vim.bo[hidden].buflisted and not vim.bo[b].buflisted, "restore first tab buffers")
workspaces.navigate(-1)
assert(vim.api.nvim_get_current_tabpage() == second, "navigation wraps")
vim.api.nvim_set_current_buf(a)
assert(vim.list_contains(buffers.list(), a), "explicitly opened shared file missing from this tab")
assert(workspaces.shared(a), "explicit shared buffer not tracked")
buffers.close_buffer(a)
assert(vim.api.nvim_buf_is_valid(a), "closing shared buffer deleted other tab's file")
assert(not vim.bo[a].buflisted, "shared buffer not detached")
vim.api.nvim_set_current_buf(b)
vim.api.nvim_buf_set_lines(b, 0, -1, false, { "unsaved" })
tabs.close()
assert(vim.api.nvim_tabpage_is_valid(second), "modified tab closed")
assert(#messages == 1, "missing modified-buffer warning")
vim.bo[b].modified = false
tabs.close()
assert(not vim.api.nvim_tabpage_is_valid(second), "tab not closed")
assert(not vim.api.nvim_buf_is_valid(b), "closed tab buffer leaked")
assert(vim.bo[a].buflisted and vim.bo[hidden].buflisted, "closing tab damaged sibling")

-- Project reopen focuses the existing tab.
require("moonshine.utils.terminal").open "/tmp/opencode"
local project_tab = vim.api.nvim_get_current_tabpage()
local projects = require "moonshine.projects"
projects.load = function()
  return {}
end
projects.save = function() end
vim.api.nvim_set_current_tabpage(first)
projects.open "/tmp/opencode"
assert(vim.api.nvim_get_current_tabpage() == project_tab, "existing project not focused")
assert(#vim.api.nvim_list_tabpages() == 2, "project reopened as duplicate tab")

-- A fresh tab inherits cwd and is inserted immediately after current.
vim.api.nvim_set_current_tabpage(first)
assert(tabs.open())
assert(vim.fn.getcwd() == root)
assert(vim.fn.tabpagenr() == 2, "new tab not adjacent")
assert(not vim.bo[a].buflisted and not vim.bo[hidden].buflisted)

-- Native deletion must not resurrect a buffer on the next tab switch.
local deleted = vim.api.nvim_get_current_buf()
vim.cmd "file delete-me"
vim.cmd "enew"
vim.cmd.bdelete(deleted)
workspaces.navigate(1)
workspaces.navigate(-1)
assert(not vim.bo[deleted].buflisted, "deleted buffer resurrected")
print "Neovide workspace tests passed"

-- Exercise the same API with Kitty remote control, without a running terminal.
vim.g.neovide = nil
vim.env.TERM_PROGRAM = "kitty"
vim.env.KITTY_LISTEN_ON = "unix:/tmp/mock-kitty"
vim.env.KITTY_WINDOW_ID = "42"
local commands = {}
vim.system = function(cmd)
  commands[#commands + 1] = cmd
  return {
    wait = function()
      return { code = 0, stdout = "" }
    end,
  }
end

assert(tabs.open())
assert(vim.deep_equal(commands[1], { "kitten", "@", "--to", vim.env.KITTY_LISTEN_ON, "launch", "--type=tab" }))
assert(tabs.open_at "/tmp/project with spaces")
assert(vim.deep_equal(
  vim.list_slice(commands[2], 5, 8),
  { "launch", "--type=tab", "--cwd=/tmp/project with spaces", "--location=neighbor" }
))
assert(not tabs.open_at "")
local current = vim.api.nvim_get_current_buf()
vim.bo[current].modified = true
tabs.close()
vim.bo[current].modified = false
assert(#commands == 2, "modified Kitty workspace closed")
tabs.close()
assert(vim.deep_equal(commands[3], { "kitten", "@", "--to", vim.env.KITTY_LISTEN_ON, "close-tab", "--match", "window_id:42" }))
vim.env.KITTY_WINDOW_ID = nil
tabs.close()
assert(#commands == 3, "Kitty close without a window ID could target another tab")
print "Kitty workspace tests passed"
vim.cmd "qa!"
