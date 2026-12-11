-- Diagnostic keymaps
-- vim.keymap.set('n', '[d', vim.diagnostic.goto_prev)
-- vim.keymap.set('n', ']d', vim.diagnostic.goto_next)
vim.keymap.set('n', '<leader>e', vim.diagnostic.open_float)
vim.keymap.set('n', '<leader>q', vim.diagnostic.setloclist)

-- Docker compose files named docker-compose.<env>.yml get the compose server
-- as well as yamlls; Neovim only recognises the bare docker-compose.yml.
vim.filetype.add({
  pattern = {
    ['.*/docker%-compose%..*%.ya?ml'] = 'yaml.docker-compose',
    ['.*/compose%..*%.ya?ml'] = 'yaml.docker-compose',
  },
})

-- LSP settings.
--  This runs whenever an LSP connects to a particular buffer.
vim.api.nvim_create_autocmd('LspAttach', {
  group = vim.api.nvim_create_augroup('UserLspAttach', { clear = true }),
  callback = function(event)
    local bufnr = event.buf

    local nmap = function(keys, func, desc)
      if desc then
        desc = 'LSP: ' .. desc
      end

      vim.keymap.set('n', keys, func, { buffer = bufnr, desc = desc })
    end

    nmap('<leader>rn', vim.lsp.buf.rename, '[R]e[n]ame')
    nmap('<leader>ca', vim.lsp.buf.code_action, '[C]ode [A]ction')
    nmap('gd', vim.lsp.buf.definition, '[G]oto [D]efinition')
    nmap('<leader>gr', require('telescope.builtin').lsp_references, '[G]oto [R]eferences')
    nmap('gI', vim.lsp.buf.implementation, '[G]oto [I]mplementation')
    nmap('<leader>D', vim.lsp.buf.type_definition, 'Type [D]efinition')
    nmap('<leader>ds', require('telescope.builtin').lsp_document_symbols, '[D]ocument [S]ymbols')
    nmap('<leader>ws', require('telescope.builtin').lsp_dynamic_workspace_symbols, '[W]orkspace [S]ymbols')

    -- See `:help K` for why this keymap
    nmap('K', vim.lsp.buf.hover, 'Hover Documentation')
    nmap('<C-k>', vim.lsp.buf.signature_help, 'Signature Documentation')

    -- Lesser used LSP functionality
    nmap('gD', vim.lsp.buf.declaration, '[G]oto [D]eclaration')
    nmap('<leader>wa', vim.lsp.buf.add_workspace_folder, '[W]orkspace [A]dd Folder')
    nmap('<leader>wr', vim.lsp.buf.remove_workspace_folder, '[W]orkspace [R]emove Folder')
    nmap('<leader>wl', function()
      print(vim.inspect(vim.lsp.buf.list_workspace_folders()))
    end, '[W]orkspace [L]ist Folders')

    -- Create a command `:Format` local to the LSP buffer. When a project ships
    -- oxfmt, format with it alone so ts_ls's own formatter doesn't fight it.
    vim.api.nvim_buf_create_user_command(bufnr, 'Format', function(_)
      local oxfmt = vim.lsp.get_clients({ bufnr = bufnr, name = 'oxfmt' })[1]
      vim.lsp.buf.format({ bufnr = bufnr, name = oxfmt and 'oxfmt' or nil })
    end, { desc = 'Format current buffer with LSP' })
  end,
})

-- nvim-cmp supports additional completion capabilities
vim.lsp.config('*', {
  capabilities = require('cmp_nvim_lsp').default_capabilities(),
})

-- Make runtime files discoverable to the server
local runtime_path = vim.split(package.path, ';')
table.insert(runtime_path, 'lua/?.lua')
table.insert(runtime_path, 'lua/?/init.lua')

vim.lsp.config('lua_ls', {
  settings = {
    Lua = {
      runtime = {
        -- Tell the language server which version of Lua you're using (most likely LuaJIT)
        version = 'LuaJIT',
        -- Setup your lua path
        path = runtime_path,
      },
      diagnostics = {
        globals = { 'vim' },
      },
      workspace = {
        library = vim.api.nvim_get_runtime_file('', true),
        checkThirdParty = false,
      },
      -- Do not send telemetry data containing a randomized but unique identifier
      telemetry = { enable = false },
    },
  },
})

-- Django templates are htmldjango, which html doesn't claim by default.
vim.lsp.config('html', {
  filetypes = { 'html', 'htmldjango' },
})

-- Setup mason so it can manage external tooling
require('mason').setup()

-- Servers Mason installs. mason-lspconfig enables every installed one.
local servers = {
  'clangd', 'rust_analyzer', 'lua_ls',
  -- Python
  'pyright', 'ruff',
  -- JavaScript, React, web
  'ts_ls', 'html', 'cssls', 'jsonls',
  -- Config, infrastructure, docs
  'yamlls', 'taplo', 'bashls', 'dockerls', 'docker_compose_language_service',
  'marksman',
  -- Java (pom.xml through lemminx)
  'jdtls', 'lemminx',
}

-- gopls is built with `go install`; without Go it fails on every start.
if vim.fn.executable('go') == 1 then
  table.insert(servers, 'gopls')
end

require('mason-lspconfig').setup {
  ensure_installed = servers,
}

-- oxlint and oxfmt run from a project's own node_modules, so the version
-- matches the repo's lint and format scripts. They only start where a project
-- has an .oxlintrc.json or .oxfmtrc.json.
vim.lsp.enable({ 'oxlint', 'oxfmt' })

-- Turn on lsp status information
require('fidget').setup()
