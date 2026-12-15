# Project workspaces

Terminal Neovim keeps using Kitty tabs (or Ghostty windows). With
`vim.g.neovide`, workspaces use Neovim tabs instead:

- `Ctrl+T`: new adjacent tab, inheriting cwd.
- `Ctrl/Alt+Q`, `Ctrl/Alt+E`: previous/next tab, wrapping.
- `Ctrl+1`–`Ctrl+9`: select tab.
- `Ctrl+W`: close tab; unsaved exclusive buffers block closing.
- `Ctrl+V`: paste clipboard. `Ctrl+Z`: no suspend.
- `<leader>tb`, Neo-tree `oo`, Oil `oo`: new workspace tab.
- `<A-P>`: open a marked project, or focus its existing tab.

Each tab has its own cwd, buffer list, and buffer ordering. Listed buffers
are switched on tab entry, so buffer navigation, pickers, Lualine, and
the Neo-tree buffer source see only the active workspace. Closing a shared
buffer through the buffer UI detaches it from this tab without deleting it
from another.

This is list isolation, not separate Neovim processes: explicitly opening
the same file in two tabs shares its contents. Registers, plugins, and
other process-wide state are still shared. Native commands that wipe a
buffer globally still affect every tab using it.

Workspace keys take precedence in Oil and Telescope. In Neovide's terminal
command editor, cancellation moves from `Ctrl+Q` to `Alt+Esc`.

Mappings use `require("moonshine.projects.tabs")`:

- `open()` opens a fresh workspace using the host's default startup behavior.
- `open_at(path)` opens a fresh workspace with `path` as its working directory.
- `close()` closes the current workspace in Neovide or Kitty, with a check for
  unsaved buffers. In Kitty it targets the tab containing `KITTY_WINDOW_ID`.

Ghostty opens a new terminal window for the open operations. To focus an
already-open project by path, use `require("moonshine.projects").open(path)`.

Focused checks:

```sh
nvim --headless -u NONE -l moonshine.nvim/projects/tests/workspaces.lua
```
