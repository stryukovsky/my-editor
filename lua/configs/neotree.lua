---@diagnostic disable: param-type-mismatch, unused-local, missing-fields, redundant-parameter
local filesystem = require "neo-tree.sources.filesystem"
local escape = require "utils.escape"
local renderer = require "neo-tree.ui.renderer"
local commands = require "neo-tree.sources.common.commands"
local system_file_explorer = require "utils.system_file_explorer"
local neotree_utils = require "neo-tree.utils"
local fs = require "neo-tree.sources.filesystem"
local notify = require "integrations.notify"
local git_actions = require "moonshine.git.commands"
local script = require "utils.script"
local neotree_clipboard =
  require "neo-tree.sources.filesystem.lib.shared_clipboard"
neotree_clipboard.setup { ttl = 30 } -- Seconds before an unpasted copy expires.

-- Reuse terminal windows; the terminal stays available in the buffer bar.
local open_files_do_not_replace_types =
  require "moonshine.utils.technical_ui_filetypes"

local function telescope_scope_opts(path)
  local relative_path = vim.fn.fnamemodify(path, ":.")
  return {
    cwd = path,
    search_dirs = { path },
    prompt_title = " Search in " .. relative_path,
    results_title = " Results in " .. relative_path,
    preview_title = "󰈙 Preview in " .. relative_path,
  }
end

local function add_to_gitignore(state)
  local node = state.tree:get_node()
  local node_path = node and (node.path or node:get_id())
  if
    not node_path
    or node.type == "message"
    or node_path:match "^git_status:"
  then
    notify.send(
      "Neo-tree",
      "Select a file or directory to ignore",
      vim.log.levels.WARN
    )
    return
  end

  local cwd = vim.fn.fnamemodify(vim.fn.getcwd(), ":p"):gsub("/$", "")
  local path = vim.fn.fnamemodify(node_path, ":p"):gsub("/$", "")
  local prefix = cwd .. "/"
  if path:sub(1, #prefix) ~= prefix then
    notify.send(
      "Neo-tree",
      "Selected path is outside the current working directory",
      vim.log.levels.WARN
    )
    return
  end

  local relative_path = path:sub(#prefix + 1)
  if relative_path == "" then
    notify.send(
      "Neo-tree",
      "Cannot add the working directory itself to .gitignore",
      vim.log.levels.WARN
    )
    return
  end
  local entry = relative_path
  if node.type == "directory" then
    entry = entry .. "/"
  end

  local gitignore = cwd .. "/.gitignore"
  local lines = vim.fn.filereadable(gitignore) == 1
      and vim.fn.readfile(gitignore)
    or {}
  local updated_lines = {}
  local found = false
  for _, line in ipairs(lines) do
    if vim.trim(line) == entry then
      found = true
    else
      table.insert(updated_lines, line)
    end
  end

  if found then
    vim.fn.writefile(updated_lines, gitignore)
    local events = require "neo-tree.events"
    events.fire_event(events.GIT_EVENT)
    notify.send("Neo-tree", "Removed from .gitignore: " .. entry)
    return
  end

  vim.fn.system { "git", "-C", cwd, "check-ignore", "-q", "--", relative_path }
  if vim.v.shell_error == 0 then
    notify.send(
      "Neo-tree",
      "Cannot turn gitignore off: another ignore rule or parent directory ignores "
        .. entry,
      vim.log.levels.WARN
    )
    return
  end

  table.insert(lines, entry)
  vim.fn.writefile(lines, gitignore)
  local events = require "neo-tree.events"
  events.fire_event(events.GIT_EVENT)
  notify.send("Neo-tree", "Added to .gitignore: " .. entry)
end

---@type neotree.Config.Base
local config = {
  event_handlers = {
    {
      event = "after_render",
      handler = function(state)
        require("mappings.neotree_git_navigation").attach(state)
      end,
    },
  },
  enable_git_status = true,
  git_status_async = true, -- <-- this is the new setting
  consider_untracked_as_git_change = true,
  use_popups_for_input = false,
  -- when opening files, do not use windows containing these filetypes or buftypes
  open_files_do_not_replace_types = open_files_do_not_replace_types,
  -- If a user has a sources list it will replace this one.
  -- Only sources listed here will be loaded.
  -- You can also add an external source by adding it's name to this list.
  -- The name used here must be the same name you would use in a require() call.
  sources = {
    "filesystem",
    "git_status",
    "document_symbols",
    "simply_buffers",
  },
  default_source = "filesystem", -- you can choose a specific source `last` here which indicates the last used source
  enable_diagnostics = false,
  enable_cursor_hijack = false, -- If enabled neotree will keep the cursor on the first letter of the filename when moving in the tree.
  hide_root_node = false, -- Hide the root node.

  retain_hidden_root_indent = false, -- IF the root node is hidden, keep the indentation anyhow.
  use_libuv_file_watcher = true,
  -- This is needed if you use expanders because they render in the indent.
  -- popup_border_style is for input and confirmation dialogs.
  -- Configurtaion of floating window is done in the individual source sections.
  -- "NC" is a special style that works well with NormalNC set
  popup_border_style = "", -- "double", "rounded", "single", "solid", (or "" to use 'winborder' on Neovim v0.11+)
  source_selector = {
    winbar = true, -- toggle to show selector on winbar
    statusline = false, -- toggle to show selector on statusline
    show_scrolled_off_parent_node = false, -- this will replace the tabs with the parent path
    -- of the top visible node when scrolled down.
    sources = {
      { source = "filesystem", display_name = " 󰉓 Fs " },
      { source = "git_status" },
      { source = "document_symbols", display_name = "  LSP " },
      { source = "simply_buffers" },
    },
  },
  commands = {
    ["open_new_window"] = function(state)
      local node = state.tree:get_node()
      if not node or not node:get_id() then
        notify.send(
          "Neo-tree",
          "Select a file or directory first",
          vim.log.levels.WARN
        )
        return
      end
      local path = node:get_id()
      if node.type ~= "directory" then
        path = vim.fn.fnamemodify(path, ":h")
      end
      require("moonshine.projects.tabs").open_at(path, { source = "Neo-tree" })
    end,
    ["open_new_terminal"] = function(state)
      local node = state.tree:get_node()
      if not node or not node:get_id() then
        notify.send(
          "Neo-tree",
          "Select a file or directory first",
          vim.log.levels.WARN
        )
        return
      end
      local path = node:get_id()
      if node.type ~= "directory" then
        path = vim.fn.fnamemodify(path, ":h")
      end
      local winid, is_neo_tree_window =
        neotree_utils.get_appropriate_window(state)
      vim.api.nvim_set_current_win(winid)
      if is_neo_tree_window then
        vim.cmd "vsplit"
      end
      require("terminal_reimagined").open_new(path)
    end,
    ["make_executable"] = function(state)
      local node = state.tree:get_node()
      if node.type == "directory" then
        notify.send(
          "Neo-tree",
          "Select a file to make it executable",
          vim.log.levels.WARN
        )
        return
      end

      local path = node:get_id()
      local executable_error = script.ensure_user_executable(path)
      if executable_error ~= "" then
        notify.send(
          "Neo-tree",
          "Cannot make executable: " .. executable_error,
          vim.log.levels.ERROR
        )
        return
      end
      notify.send("Neo-tree", "Executable: " .. node.name, vim.log.levels.INFO)
    end,
    ["edit_mode"] = function(state)
      local node = state.tree:get_node()
      local path = node:get_id()
      local current_mode, mode_error = script.mode_string(path)
      if not current_mode then
        notify.send(
          "Neo-tree",
          "Cannot read mode: " .. mode_error,
          vim.log.levels.ERROR
        )
        return
      end

      vim.ui.input({
        prompt = "chmod " .. node.name .. ": ",
        default = current_mode,
      }, function(mode)
        if not mode then
          return
        end
        local success, changed_or_error = script.set_mode(path, vim.trim(mode))
        if not success then
          notify.send(
            "Neo-tree",
            "Cannot change mode: " .. changed_or_error,
            vim.log.levels.ERROR
          )
          return
        end
        local message = changed_or_error and "Mode updated: "
          or "Mode unchanged: "
        notify.send("Neo-tree", message .. node.name, vim.log.levels.INFO)
      end)
    end,

    ["system_open"] = function(state)
      local node = state.tree:get_node()
      local path = node:get_id()
      -- macOs: open file in default application in the background.
      local sysname = vim.loop.os_uname().sysname
      if sysname == "Darwin" then
        vim.fn.jobstart({ "open", path }, { detach = true })
      elseif sysname == "Linux" then
        vim.fn.jobstart({ "xdg-open", path }, { detach = true })
      else
        vim.print("Unknown platform " .. sysname)
      end
    end,
    ["open_parent_folder"] = function(state)
      local node = state.tree:get_node()
      local path = node:get_id()
      system_file_explorer(path)
    end,
    ["go_deep"] = function(state)
      if state.name == "filesystem" then
        require("utils.neotree_utils").go_deep(state)
        return
      end
      local node = state.tree:get_node()
      if node:has_children() then
        if not node:is_expanded() then
          node:expand()
          renderer.redraw(state)
        end
        local children = node:get_child_ids()
        if #children > 0 then
          renderer.focus_node(state, children[1])
        end
      else
        require("neo-tree.sources." .. state.name .. ".commands").open(state)
      end
    end,
    ["go_shallow"] = function(state)
      local node = state.tree:get_node()
      if
        (node.type == "directory" or node:has_children()) and node:is_expanded()
      then
        if state.name == "filesystem" then
          filesystem.toggle_directory(state, node, node:get_id())
        else
          node:collapse()
          renderer.redraw(state)
        end
      elseif node:get_parent_id() then
        renderer.focus_node(state, node:get_parent_id())
      end
    end,
    ["slash_search"] = function()
      require("moonshine.slashing").prompt()
    end,
    ["telescope_grep"] = function(state)
      local node = state.tree:get_node()
      local path = node:get_id()
      if node.type ~= "directory" then
        path = vim.fn.fnamemodify(path, ":h")
      end
      require "moonshine.utils.ui_prevent_mess"()
      require("telescope_pretty_picker").show_search(telescope_scope_opts(path))
    end,
    ["create_fs_item"] = function(state)
      -- after creation of even nested item it will be focused
      -- WARN: probably in future issues with compatibility
      commands.add(
        state,
        neotree_utils.wrap(function(arg_state, arg_node_or_path)
          fs.show_new_children(arg_state, arg_node_or_path)
          fs.navigate(arg_state, nil, arg_node_or_path)
        end, state)
      )
    end,
    ["copy_path"] = function(state)
      local node = state.tree:get_node()
      local filepath = node and node.path
      if not filepath or node.type == "message" then
        return
      end
      local filename = vim.fs.basename(filepath)
      local modify = vim.fn.fnamemodify

      local results = {
        modify(filepath, ":."),
        filepath,
        modify(filepath, ":~"),
        filename,
        modify(filename, ":r"),
        modify(filename, ":e"),
      }

      vim.ui.select({
        "1. Path relative to CWD: " .. results[1],
        "2. Absolute path: " .. results[2],
        "3. Path relative to HOME: " .. results[3],
        "4. Filename: " .. results[4],
        "5. Filename without extension: " .. results[5],
        "6. Extension of the filename: " .. results[6],
      }, { prompt = "Choose to copy to clipboard:" }, function(choice)
        if choice then
          local i = tonumber(choice:sub(1, 1))
          if i then
            local result = results[i]
            vim.fn.setreg("+", result)
            notify.send("Neotree", "Copied: " .. result, vim.log.levels.INFO)
          else
            vim.notify "Invalid selection"
          end
        else
          vim.notify "Selection cancelled"
        end
      end)
    end,
    -- Visual-line `y`: filenames only. The buffer line also has indent, icons, git marks.
    ["copy_path_visual"] = function(_, selected_nodes)
      local names = {}
      for _, node in ipairs(selected_nodes or {}) do
        if
          node.type ~= "message"
          and type(node.name) == "string"
          and node.name ~= ""
        then
          names[#names + 1] = node.name
        end
      end
      if #names == 0 then
        return
      end
      local text = table.concat(names, "\n")
      vim.fn.setreg("+", text, #names > 1 and "l" or "c")
      notify.replace("neotree.yank", "Neotree", text)
    end,
  }, -- A list of functions
  window = { -- see https://github.com/MunifTanjim/nui.nvim/tree/main/lua/nui/popup for
    auto_expand_width = false, -- expand the window when file exceeds the window width. does not work with position = "float"

    -- position = "50%", -- 50% means center it
    follow_current_file = {
      enabled = true, -- This will find and focus the file in the active buffer every time
      --               -- the current file is changed while the tree is open.
      leave_dirs_open = false, -- `false` closes auto expanded dirs, such as with `:Neotree reveal`
    },
    group_empty_dirs = true, -- when true, empty folders will be grouped together
    mappings = {
      ["h"] = "go_shallow",
      ["l"] = "go_deep",
      ["<cr>"] = "go_deep",
      ["f"] = "slash_search",
      ["<A-f>"] = "slash_search",
      ["y"] = "copy_path",
      ["R"] = "noop",
      ["<leader>rr"] = "refresh",
      ["<Tab>"] = "noop",
      ["<C-;>"] = "noop",
      ["<space>"] = "noop",
      ["/"] = "noop",
      -- ["<esc>"] = "cancel", -- close preview or floating neo-tree window
      ["<esc>"] = function(state)
        commands.cancel(state)
        escape()
      end, -- close preview or floating neo-tree window
      ["P"] = {
        "toggle_preview",
        config = {
          use_float = true,
          title = "Neo-tree Preview", -- You can define a custom title for the preview floating window.
        },
      },
      -- ["<C-f>"] = { "scroll_preview", config = {direction = -10} },
      -- ["<C-b>"] = { "scroll_preview", config = {direction = 10} },
      -- ["l"] = "focus_preview",
      ["S"] = "noop",
      -- ["S"] = "split_with_window_picker",
      ["s"] = "noop",
      -- ["sr"] = "open_rightbelow_vs",
      -- ["sl"] = "open_leftabove_vs",
      -- ["s"] = "vsplit_with_window_picker",
      ["t"] = "noop",
      -- ["<cr>"] = "open_drop",
      ["z"] = "noop",
      ["C"] = "close_all_subnodes",
      ["w"] = "close_all_nodes",
      ["W"] = "expand_all_subnodes",
      -- ["q"] = "close_window",
      ["?"] = "show_help",
      ["<A-,>"] = "prev_source",
      ["<A-.>"] = "next_source",
    },
  },
  filesystem = {
    commands = {
      lsp_rename = require("integrations.neotree_lsp_rename").rename,
      copy_to_clipboard = neotree_clipboard.copy,
      copy_to_clipboard_visual = neotree_clipboard.copy_visual,
      paste_from_clipboard = neotree_clipboard.paste,
    },
    hijack_netrw_behavior = "disabled",
    window = {
      mappings = {
        ["oo"] = "open_new_window",
        ["<leader>tn"] = "open_new_terminal",
        ["O"] = "open_parent_folder",
        ["F"] = "telescope_grep",
        ["<A-F>"] = "telescope_grep",
        ["<A-i>"] = "show_file_details",
        ["I"] = add_to_gitignore,
        ["<C-x>"] = "clear_filter",
        ["<C-c>"] = "clear_filter",
        ["s"] = "git_add_file",
        ["u"] = "git_unstage_file",
        ["a"] = "create_fs_item",
        ["c"] = "copy_to_clipboard", -- takes text input for destination, also accepts the config.show_path and config.insert_as options
        ["d"] = "delete",
        ["A"] = "add_directory", -- also accepts the config.show_path and config.insert_as options.
        ["m"] = "edit_mode",
        ["r"] = "lsp_rename",
        ["<leader>rn"] = "rename",
        ["p"] = "paste_from_clipboard",
        ["x"] = "cut_to_clipboard",
        ["e"] = "make_executable",
      },
    },
    filtered_items = {
      visible = false, -- when true, they will just be displayed differently than normal items
      force_visible_in_empty_folder = false, -- when true, hidden files will be shown if the root folder is otherwise empty
      show_hidden_count = false, -- when true, the number of hidden items in each folder will be shown as the last entry
      hide_dotfiles = false,
      hide_gitignored = false,
      hide_by_name = {
        ".DS_Store",
        "thumbs.db",
        ".git",
        --"node_modules",
      },
    },
  },
  git_status = {
    window = {
      mappings = {
        ["I"] = add_to_gitignore,
        ["f"] = "slash_search",
        ["S"] = "git_add_all",
        ["s"] = "git_add_file",
        ["u"] = "git_unstage_file",
        ["x"] = "git_revert_file",
        ["c"] = "git_commit",
        ["p"] = "git_pull",
        ["P"] = "git_push",
        ["F"] = "git_fetch", -- f stays search in this panel.
        ["C"] = git_actions.checkpoint,
        ["l"] = "go_deep",
        ["mc"] = git_actions.merge_continue,
        ["ma"] = git_actions.merge_abort,
        ["ta"] = git_actions.stash,
        ["tp"] = git_actions.stash_pop,
        ["bc"] = "git_branch_create",
        ["br"] = "git_branch_rename",
        ["mr"] = function(state)
          require("telescope_pretty_picker").show_remotes { state = state }
        end,
        -- Neo-tree's single-key m/t defaults use nowait, blocking these aliases.
        ["m"] = "noop",
        ["t"] = "noop",
        ["gt"] = "noop",
        ["gu"] = "noop",
        ["gU"] = "noop",
        ["gr"] = "noop",
        ["gc"] = "noop",
        ["gp"] = "noop",
        ["gl"] = "noop",
        ["b"] = "noop",
        ["o"] = "noop",
        ["oc"] = "noop",
        ["od"] = "noop",
        ["om"] = "noop",
        ["on"] = "noop",
        ["os"] = "noop",
        ["ot"] = "noop",
        ["gg"] = "noop",
        ["G"] = "noop",
        ["h"] = "go_shallow",
        ["<cr>"] = "go_deep",
      },
    },
  },

  buffers = {
    window = {
      mappings = {
        ["r"] = "noop",
        ["b"] = "noop",
        ["<leader>rn"] = "noop",
      },
    },
  },
  document_symbols = {
    follow_cursor = true,
    components = {
      source_line = function(_, node)
        local range = node.extra and node.extra.selection_range
        return {
          text = range and tostring(range.start[1] + 1) or "",
          highlight = "NeoTreeDimText",
        }
      end,
    },
    renderers = {
      root = {
        { "indent" },
        { "icon", default = "󰈙" },
        { "name", zindex = 10 },
      },
      -- Keep kind colors and icons; align source lines at the right edge.
      symbol = {
        {
          "indent",
          with_expanders = true,
          expander_collapsed = "",
          expander_expanded = "",
        },
        { "kind_icon", default = "?" },
        {
          "container",
          content = {
            { "name", zindex = 10 },
            { "source_line", zindex = 20, align = "right" },
          },
        },
      },
    },
    window = {
      mappings = {
        ["<cr>"] = "open",
        ["r"] = "rename",
        ["<leader>rn"] = "rename",
        ["y"] = "copy_path",
        ["/"] = "noop",
        ["f"] = "slash_search",
        ["<A-f>"] = "slash_search",
        ["<C-r>"] = function() end,
        ["F"] = "noop",
        ["<A-F>"] = "noop",
      },
    },
  },
  simply_buffers = {
    renderers = {
      file = {
        { "indent" },
        { "icon" },
        { "name" },
        { "modified", align = "right" },
      },
    },
    window = {
      mappings = {
        ["<cr>"] = "open",
        ["l"] = "open",
        ["f"] = "slash_search",
        ["<A-f>"] = "slash_search",
        ["/"] = "noop",
        ["r"] = "noop",
        ["y"] = "yank_names",
        ["a"] = "noop",
        ["A"] = "noop",
        ["d"] = "noop",
        ["T"] = "noop",
        ["u"] = "noop",
        ["U"] = "noop",
        ["x"] = "close_buffer",
        ["X"] = "close_unprotected",
        ["p"] = "noop",
        ["c"] = "noop",
        ["m"] = "noop",
        ["<C-r>"] = "noop",
        ["<C-S-i>"] = "noop",
        ["P"] = "noop",
        ["w"] = "noop",
      },
    },
  },
}

-- Global commands only fill missing names in Neo-tree. Override each source so
-- built-in Git handlers cannot replace Moonshine's input/completion integration.
local git_ui_commands = {
  git_commit = git_actions.commit,
  git_commit_and_push = git_actions.commit_and_push,
  git_branch_create = git_actions.branch_create,
  git_branch_rename = git_actions.branch_rename,
  git_fetch = git_actions.fetch,
  git_pull = git_actions.pull,
  git_push = git_actions.push,
}
for _, source in ipairs(config.sources) do
  config[source].commands =
    vim.tbl_extend("force", config[source].commands or {}, git_ui_commands)
end

require("neo-tree").setup(config)
