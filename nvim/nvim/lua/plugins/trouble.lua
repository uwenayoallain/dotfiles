vim.keymap.set("n", "<leader>xx", "<cmd>Trouble diagnostics toggle<cr>",
  {silent = true, noremap = true, desc = "Diagnostics (Trouble)"}
)
vim.keymap.set("n", "<leader>xw", "<cmd>Trouble diagnostics toggle<cr>",
  {silent = true, noremap = true, desc = "Workspace diagnostics (Trouble)"}
)
vim.keymap.set("n", "<leader>xd", "<cmd>Trouble diagnostics toggle filter.buf=0<cr>",
  {silent = true, noremap = true, desc = "Buffer diagnostics (Trouble)"}
)
vim.keymap.set("n", "<leader>xl", "<cmd>Trouble loclist toggle<cr>",
  {silent = true, noremap = true, desc = "Location list (Trouble)"}
)
vim.keymap.set("n", "<leader>xq", "<cmd>Trouble qflist toggle<cr>",
  {silent = true, noremap = true, desc = "Quickfix list (Trouble)"}
)
vim.keymap.set("n", "gR", "<cmd>Trouble lsp_references toggle<cr>",
  {silent = true, noremap = true, desc = "LSP references (Trouble)"}
)

-- Diagnostic signs. Font Awesome glyphs exist in Nerd Fonts 2 and 3 alike.
vim.diagnostic.config({
  signs = {
    text = {
      [vim.diagnostic.severity.ERROR] = "\u{f057}",
      [vim.diagnostic.severity.WARN] = "\u{f071}",
      [vim.diagnostic.severity.HINT] = "\u{f0eb}",
      [vim.diagnostic.severity.INFO] = "\u{f05a}",
    },
  },
})
