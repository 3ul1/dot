-- ============================================================================
-- Globals
-- ============================================================================
vim.g.mapleader        = " "
vim.g.maplocalleader   = " "

-- ============================================================================
-- Options
-- ============================================================================
-- UI & Behavior
vim.opt.background     = "dark"
vim.opt.mouse          = ""
vim.opt.title          = true
vim.opt.number         = true
vim.opt.relativenumber = true
vim.opt.scrolloff      = 10 -- Keep cursor 10 lines away from screen edges
vim.opt.wrap           = false
vim.opt.splitbelow     = true
vim.opt.splitright     = true
vim.opt.signcolumn     = "yes" -- Prevent layout shifts when diagnostics appear
vim.opt.winborder      = "bold"
vim.opt.cursorline     = true
vim.opt.guicursor:append("i:block-blinkwait500-blinkon500-blinkoff500")
vim.opt.wildoptions    = "pum,fuzzy"         -- Native fuzzy command line completion
vim.opt.wildmode       = "longest:full,full" -- Shell-like completion behavior

-- Timing & Performance
vim.opt.updatetime     = 300 -- Trigger background events and diagnostics faster
vim.opt.timeoutlen     = 500 -- Wait less time for mapped key sequences

-- Formatting & Search
vim.opt.expandtab      = true
vim.opt.shiftwidth     = 4
vim.opt.tabstop        = 4
vim.opt.softtabstop    = 4
vim.opt.ignorecase     = true
vim.opt.smartcase      = true
vim.keymap.set('n', '<Esc>', '<cmd>nohlsearch<CR>')

vim.api.nvim_create_autocmd("TextYankPost", {
    group = vim.api.nvim_create_augroup("YankHighlight", { clear = true }),
    callback = function() vim.highlight.on_yank() end,
})

-- System & Files
vim.opt.clipboard        = "unnamedplus" -- Sync with system OS clipboard
vim.opt.swapfile         = false
vim.opt.undofile         = true

-- ============================================================================
-- Built-in Tools & Integrations
-- ============================================================================
-- Netrw
vim.g.netrw_banner       = 0
vim.g.netrw_liststyle    = 3
vim.g.netrw_browse_split = 4

-- FZF (Executable)
vim.opt.rtp:append("/opt/homebrew/opt/fzf")
vim.keymap.set("n", "<leader>ff", ":FZF<CR>")

-- Ripgrep
vim.opt.grepprg    = "rg --vimgrep --no-heading --smart-case"
vim.opt.grepformat = "%f:%l:%c:%m"

vim.keymap.set("n", "<leader>fg", function()
    local term = vim.fn.input("grep ❯ ")
    if term == "" then return end
    vim.cmd("silent grep " .. vim.fn.shellescape(term))
    vim.fn.setqflist({}, "r", { title = "grep ❯ " .. term })
    vim.cmd("copen")
end)

-- ============================================================================
-- Quickfix Menu
-- ============================================================================
vim.keymap.set("n", "[q", ":cprev<CR>zz")
vim.keymap.set("n", "]q", ":cnext<CR>zz")

vim.keymap.set("n", "<leader>q", function()
    if vim.fn.getqflist({ winid = 0 }).winid > 0 then
        vim.cmd("cclose")
    else
        vim.cmd("copen")
    end
end)

vim.keymap.set("n", "[l", ":lprev<CR>zz")
vim.keymap.set("n", "]l", ":lnext<CR>zz")

vim.keymap.set("n", "<leader>l", function()
    if vim.fn.getloclist(0, { winid = 0 }).winid > 0 then
        vim.cmd("lclose")
    else
        vim.cmd("lopen")
    end
end)

vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("QuickFixLogic", { clear = true }),
    pattern = "qf",
    callback = function()
        vim.opt_local.relativenumber = false
        vim.opt_local.winbar = ""
        -- Jump and close
        vim.keymap.set("n", "<CR>", "<CR>:cclose<CR>", { buffer = true, silent = true })
        -- Preview and return focus
        vim.keymap.set("n", "<leader>p", "<CR><C-w>p", { buffer = true, silent = true })
    end,
})

-- ============================================================================
-- Shortcuts
-- ============================================================================
-- Git (signs, history, blame)
require("git").setup()
vim.opt.statusline:append(" %{v:lua.require'git'.status()}")

-- Project tree (incl. changed files) & path winbar
require("project_tree").setup()

-- ============================================================================
-- LSP Configurations
-- ============================================================================
-- Enable native fuzzy matching for omnifunc
vim.opt.completeopt = { "menuone", "noselect", "fuzzy" }

-- Automatically discovers and loads configs from the `lsp/` directory
vim.lsp.enable({ "csharp-ls", "dartls", "gopls", "jdtls", "lua-ls", "terraformls", "ts-ls", "zls" })

-- Format with gq (formatexpr is set to the LSP on attach)
vim.api.nvim_create_autocmd("LspAttach", {
    callback = function(args)
        local opts = { buffer = args.buf }
        vim.keymap.set("n", "<leader>d", vim.diagnostic.open_float, opts)
    end,
})

vim.opt.statusline:append(" %{luaeval('vim.lsp.status()')}")

-- ============================================================================
-- Plugins
-- ============================================================================
require("llm_complete").setup({
    url = "http://127.0.0.1:11434/api/generate",
    model = "qwen2.5-coder:7b-base",
})

-- ============================================================================
-- Theme
-- ============================================================================
require("theme").setup()
