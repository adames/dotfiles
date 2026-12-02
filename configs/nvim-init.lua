-- Bootstrap lazy.nvim
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
  vim.fn.system({
    "git", "clone", "--filter=blob:none",
    "https://github.com/folke/lazy.nvim.git",
    "--branch=stable", lazypath,
  })
end
vim.opt.rtp:prepend(lazypath)

-- Leader before plugins load
vim.g.mapleader      = " "
vim.g.maplocalleader = " "

local opt = vim.opt
opt.number         = true
opt.relativenumber = true
opt.expandtab      = true
opt.tabstop        = 2
opt.shiftwidth     = 2
opt.smartindent    = true
opt.ignorecase     = true
opt.smartcase      = true
opt.swapfile       = false
opt.undofile       = true
opt.undodir        = vim.fn.stdpath("data") .. "/undo"
opt.termguicolors  = true
opt.signcolumn     = "yes"
opt.updatetime     = 250
opt.splitbelow     = true
opt.splitright     = true

require("lazy").setup({

  {
    "catppuccin/nvim", name = "catppuccin", priority = 1000,
    config = function() vim.cmd.colorscheme("catppuccin-mocha") end,
  },

  -- Icons for fzf-lua and oil.nvim. Mocks nvim-web-devicons so plugins
  -- that look for it by name still resolve.
  {
    "echasnovski/mini.icons",
    config = function()
      require("mini.icons").setup()
      MiniIcons.mock_nvim_web_devicons()
    end,
  },

  {
    "nvim-treesitter/nvim-treesitter",
    build = ":TSUpdate",
    config = function()
      require("nvim-treesitter").setup()
      -- Parsers compile with tree-sitter-cli; a Mac without it gets
      -- plain syntax instead of install errors.
      if vim.fn.executable("tree-sitter") == 0 then return end
      require("nvim-treesitter").install({
        -- javascript: the typescript parser doesn't cover plain .js.
        -- lua/markdown: this repo's own two languages (nvim config, docs).
        "python", "typescript", "javascript", "tsx", "bash", "json", "yaml",
        "lua", "markdown",
      })
      vim.api.nvim_create_autocmd("FileType", {
        pattern = "*",
        callback = function() pcall(vim.treesitter.start) end,
      })
    end,
  },

  -- LSP via system-installed servers — no mason. Each server is
  -- gated on its binary, so a machine missing one degrades to plain
  -- editing instead of erroring on every buffer.
  {
    "neovim/nvim-lspconfig",
    config = function()
      vim.api.nvim_create_autocmd("LspAttach", {
        group = vim.api.nvim_create_augroup("UserLspAttach", { clear = true }),
        callback = function(ev)
          local map = function(k, fn, d) vim.keymap.set("n", k, fn, { buffer = ev.buf, desc = d }) end
          map("gd", vim.lsp.buf.definition, "Go to definition")
          map("gr", vim.lsp.buf.references, "Find references")
          map("K",  vim.lsp.buf.hover,       "Hover documentation")
          map("<leader>rn", vim.lsp.buf.rename, "Rename symbol")
          map("<leader>=", vim.lsp.buf.format, "Format buffer")
        end,
      })

      if vim.fn.executable("pyright-langserver") == 1 then
        vim.lsp.enable("pyright")
      end

      -- JS/TS. Spelled out by hand rather than via lspconfig's `ts_ls`: that one
      -- runs typescript-language-server, which wraps the tsserver.js that
      -- TypeScript 7 stopped shipping. `tsc --lsp` is TS 7's own Go-native
      -- server — one brew formula, no node_modules required, so a loose
      -- .ts file in /tmp gets diagnostics like anything else.
      if vim.fn.executable("tsc") == 1 then
        vim.lsp.config("tsgo", {
          cmd = { "tsc", "--lsp", "--stdio" },
          filetypes = { "typescript", "typescriptreact", "javascript", "javascriptreact" },
          root_markers = { "tsconfig.json", "jsconfig.json", "package.json", ".git" },
        })
        vim.lsp.enable("tsgo")
      end

    end,
  },

  {
    "ibhagwan/fzf-lua",
    config = function()
      require("fzf-lua").setup({})
      local map = vim.keymap.set
      map("n", "<leader>ff", "<cmd>FzfLua files<cr>",     { desc = "Files" })
      map("n", "<leader>fg", "<cmd>FzfLua live_grep<cr>", { desc = "Live grep" })
      map("n", "<leader>fb", "<cmd>FzfLua buffers<cr>",   { desc = "Buffers" })
      map("n", "<leader>gs", "<cmd>FzfLua git_status<cr>", { desc = "Git status" })
    end,
  },

  -- File nav uses native marks (m{a-z} / '{a-z}) — no harpoon plugin.

  -- File explorer as a buffer. `-` opens the parent dir; edit names like text.
  {
    "stevearc/oil.nvim",
    config = function()
      require("oil").setup({
        view_options = { show_hidden = true },
        skip_confirm_for_simple_edits = true,
      })
      vim.keymap.set("n", "-", "<cmd>Oil<cr>", { desc = "Open parent dir" })
    end,
  },

  -- No DAP/neotest: debug with breakpoint()/pdb, test with pytest in a tmux pane.
}, {
  rocks = { enabled = false },
})
