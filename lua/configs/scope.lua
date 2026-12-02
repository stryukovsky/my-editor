-- Terminal instances already isolate projects. Only Neovide needs tab workspaces.
if vim.g.neovide then
  require("moonshine.projects.workspaces").setup()
end
