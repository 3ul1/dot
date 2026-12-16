local M = {}

local palette_file = vim.fs.dirname(vim.fn.stdpath("config")) .. "/themes/current/nvim.lua"
local applied_path

local function apply(force)
    local path = vim.uv.fs_realpath(palette_file)
    if not path then
        if force then
            vim.notify("No active theme. Run ~/.config/themes/theme set plex.", vim.log.levels.WARN)
        end
        return
    end
    if not force and path == applied_path then return end

    local colors = dofile(palette_file)
    local highlights = {
        -- ====================================================================
        -- Core UI
        -- ====================================================================
        Normal                       = { fg = colors.foreground, bg = "NONE" },
        WinSeparator                 = { fg = colors.separator, bg = "NONE", bold = false },
        Visual                       = { fg = colors.selection_foreground, bg = colors.selection_background },
        LineNr                       = { fg = colors.bright_black },
        Cursor                       = { fg = colors.background, bg = colors.cursor },
        CursorLine                   = { bg = colors.selection_background },
        CursorLineNr                 = { fg = colors.foreground, bold = true },

        -- Search
        Search                       = { fg = colors.background, bg = colors.yellow },
        IncSearch                    = { fg = colors.background, bg = colors.bright_yellow },

        -- Floating Windows
        NormalFloat                  = { fg = colors.foreground, bg = "NONE" },
        FloatBorder                  = { fg = colors.bright_black, bg = "NONE" },

        -- ====================================================================
        -- Syntax
        -- ====================================================================
        Comment                      = { fg = colors.bright_black },
        String                       = { fg = colors.green },
        Keyword                      = { fg = colors.red },
        Delimiter                    = { fg = colors.foreground },
        Operator                     = { fg = colors.foreground },
        Special                      = { fg = colors.cyan },
        Identifier                   = { fg = colors.blue },
        Function                     = { fg = colors.blue },
        Type                         = { fg = colors.magenta },
        Statement                    = { fg = colors.red },
        PreProc                      = { fg = colors.yellow },
        Constant                     = { fg = colors.yellow },
        ["@variable"]                = { fg = colors.foreground },

        ["@lsp.type.namespace.java"] = { fg = colors.foreground },
        ["@lsp.type.modifier.java"]  = { fg = colors.red },
        javaClassDecl                = { fg = colors.red },
        javaScopeDecl                = { fg = colors.red },
        javaExternal                 = { fg = colors.red },
        javaTypedef                  = { fg = colors.red },
        javaType                     = { fg = colors.red },

        -- ====================================================================
        -- Tools & Plugins
        -- ====================================================================
        -- Diagnostics
        DiagnosticError              = { fg = colors.bright_red },
        DiagnosticWarn               = { fg = colors.bright_yellow },
        DiagnosticInfo               = { fg = colors.bright_cyan },
        DiagnosticHint               = { fg = colors.bright_white },

        -- Quickfix Window
        QuickFixLine                 = { bg = colors.yellow, fg = colors.background, bold = true },
        qfFileName                   = { fg = colors.blue, bold = true },
        qfLineNr                     = { fg = colors.yellow },
        qfError                      = { fg = colors.red },
        qfSeparator                  = { fg = colors.bright_black },

        -- Autocomplete Popup Menu
        Pmenu                        = { bg = colors.selection_background, fg = colors.foreground },
        PmenuSel                     = { bg = colors.foreground, fg = colors.background, bold = true },
        PmenuSbar                    = { bg = colors.background },
        PmenuThumb                   = { bg = colors.bright_black },
        PmenuMatch                   = { fg = colors.cyan, bold = true },
        PmenuMatchSel                = { fg = colors.cyan, bold = true },

        -- LLM
        LLM                          = { fg = colors.bright_magenta },

        -- Git & Project Tree
        Directory                    = { fg = colors.blue },
        Added                        = { fg = colors.green },
        Changed                      = { fg = colors.yellow },
        Removed                      = { fg = colors.red },

        -- ====================================================================
        -- Messages & Statusline
        -- ====================================================================
        -- System Messages
        OkMsg                        = { fg = colors.bright_green },
        MoreMsg                      = { fg = colors.bright_green },
        Question                     = { fg = colors.bright_green },
        WarningMsg                   = { fg = colors.bright_yellow },
        ErrorMsg                     = { fg = colors.bright_red },
        Error                        = { fg = colors.bright_red },

        -- Statusline & winbar
        StatusLine                   = { fg = colors.foreground, bg = "NONE", bold = true, underline = true },
        StatusLineNC                 = { fg = colors.bright_black, bg = "NONE" },
        WinBar                       = { fg = colors.foreground, bg = "NONE" },
        WinBarNC                     = { fg = colors.bright_black, bg = "NONE" },
        ModeMsg                      = { fg = colors.bright_white, bold = true },

        -- Misc
        Title                        = { fg = colors.bright_white, bold = true },
        Todo                         = { fg = colors.yellow, bold = true },
    }

    for group, opts in pairs(highlights) do
        vim.api.nvim_set_hl(0, group, opts)
    end
    applied_path = path
end

function M.setup()
    vim.api.nvim_create_user_command("ThemeReload", function() apply(true) end, {})
    vim.api.nvim_create_autocmd("FocusGained", {
        group = vim.api.nvim_create_augroup("Theme", { clear = true }),
        callback = function() apply(false) end,
    })
    apply(true)
end

return M
