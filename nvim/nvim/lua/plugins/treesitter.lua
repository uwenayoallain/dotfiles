-- [[ Configure Treesitter ]]
-- See `:help nvim-treesitter`. On the main branch the plugin only installs
-- parsers and queries; Neovim does the highlighting itself.
local parsers = {
  'go', 'lua', 'python', 'rust', 'typescript', 'regex',
  'bash', 'markdown', 'markdown_inline', 'kdl', 'sql', 'terraform',
  'html', 'css', 'javascript', 'yaml', 'json', 'toml',
  'jsdoc', 'htmldjango', 'java', 'xml', 'properties', 'dockerfile', 'nginx',
  'make', 'gitignore', 'git_config', 'gitcommit', 'git_rebase', 'diff',
  'vim', 'vimdoc', 'query',
}

-- Installs only what is missing, in the background.
require('nvim-treesitter').install(parsers)

vim.api.nvim_create_autocmd('FileType', {
  group = vim.api.nvim_create_augroup('UserTreesitter', { clear = true }),
  callback = function(args)
    -- Fails quietly for filetypes with no parser (.env, .cmd), which keep
    -- regular Vim syntax highlighting.
    if not pcall(vim.treesitter.start, args.buf) then
      return
    end
    vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
  end,
})

-- Incremental selection is built into Neovim 0.12 (`:help v_an`); these keep
-- the old keys on top of it.
vim.keymap.set('n', '<c-space>', 'van', { remap = true, desc = 'Select treesitter node' })
vim.keymap.set('x', '<c-space>', 'an', { remap = true, desc = 'Grow selection' })
vim.keymap.set('x', '<c-backspace>', 'in', { remap = true, desc = 'Shrink selection' })

-- Swap function parameters
require('nvim-treesitter-textobjects').setup({})
vim.keymap.set('n', '<leader>a', function()
  require('nvim-treesitter-textobjects.swap').swap_next('@parameter.inner')
end, { desc = 'Swap parameter with next' })
vim.keymap.set('n', '<leader>A', function()
  require('nvim-treesitter-textobjects.swap').swap_previous('@parameter.inner')
end, { desc = 'Swap parameter with previous' })
