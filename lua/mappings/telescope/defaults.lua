local wrap_telescope_action = require "mappings.telescope_action_wrapper"
local yank_selection = require("mappings.telescope.yank").yank_selection

local function focus_preview(prompt_bufnr)
  local action_state = require "telescope.actions.state"
  local picker = action_state.get_current_picker(prompt_bufnr)
  if picker.previewer then
    local prompt_win = picker.prompt_win
    local previewer = picker.previewer
    local winid = previewer.state.winid
    local bufnr = previewer.state.bufnr
    vim.keymap.set("n", "<Tab>", function()
      vim.cmd(string.format("noautocmd lua vim.api.nvim_set_current_win(%s)", prompt_win))
    end, { buffer = bufnr })

    vim.keymap.set("n", "<Esc>", function()
      vim.cmd(string.format("noautocmd lua vim.api.nvim_set_current_win(%s)", prompt_win))
    end, { buffer = bufnr })

    vim.keymap.set({ "n", "i", "v", "x" }, "<A-w>", function() end, { buffer = bufnr })
    vim.keymap.set({ "n", "i", "v", "x" }, "<A-a>", function() end, { buffer = bufnr })
    vim.keymap.set({ "n", "i", "v", "x" }, "<A-s>", function() end, { buffer = bufnr })
    vim.keymap.set({ "n", "i", "v", "x" }, "<A-d>", function() end, { buffer = bufnr })

    vim.cmd(string.format("noautocmd lua vim.api.nvim_set_current_win(%s)", winid))
  end
end
local function dummy() end
local actions = require "telescope.actions"
local open_with_trouble = require("trouble.sources.telescope").open
local mappings = {
  n = {
    ["<Esc>"] = actions.close,
    ["q"] = actions.close,
    ["y"] = yank_selection,
    ["f"] = dummy,
    ["<C-h>"] = actions.results_scrolling_left,
    ["<C-l>"] = actions.results_scrolling_right,
    ["<C-j>"] = actions.results_scrolling_down,
    ["<C-k>"] = actions.results_scrolling_up,
    ["<A-t>"] = wrap_telescope_action(open_with_trouble),
    ["<A-a>"] = dummy,
    ["<A-s>"] = dummy,
    ["<A-d>"] = dummy,
    ["<A-w>"] = dummy,
    ["<Tab>"] = focus_preview,
    ["<A-q>"] = dummy,
    ["<leader><leader>"] = dummy,
  },
  i = {
    ["<C-c>"] = actions.close,
    ["<C-h>"] = actions.results_scrolling_left,
    ["<C-l>"] = actions.results_scrolling_right,
    ["<C-j>"] = actions.results_scrolling_down,
    ["<C-k>"] = actions.results_scrolling_up,
    ["<A-t>"] = wrap_telescope_action(open_with_trouble),
    ["<A-a>"] = dummy,
    ["<A-s>"] = dummy,
    ["<A-d>"] = dummy,
    ["<A-w>"] = dummy,
    ["<A-q>"] = dummy,
  },
}

if vim.g.neovide then
  local workspaces = require "moonshine.projects.workspaces"
  local tabs = require "moonshine.projects.tabs"
  local function workspace_action(action)
    return function(prompt_bufnr)
      actions.close(prompt_bufnr)
      action()
    end
  end
  local bindings = {
    ["<C-t>"] = tabs.open,
    ["<C-q>"] = function()
      workspaces.navigate(-1)
    end,
    ["<C-e>"] = function()
      workspaces.navigate(1)
    end,
    ["<C-w>"] = tabs.close,
  }
  bindings["<A-q>"] = bindings["<C-q>"]
  bindings["<A-e>"] = bindings["<C-e>"]
  for _, mode in ipairs { "n", "i" } do
    for key, action in pairs(bindings) do
      mappings[mode][key] = workspace_action(action)
    end
  end
end

return mappings
