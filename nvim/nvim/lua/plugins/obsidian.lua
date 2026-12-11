require("obsidian").setup({
  workspaces = {
    {
      name = "Notes",
      path = "~/notes",
    },
  },
  -- render-markdown draws markdown; obsidian's own UI would draw it twice.
  ui = { enable = false },
})
