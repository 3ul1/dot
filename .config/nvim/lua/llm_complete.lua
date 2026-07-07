local M = {}

local config = {
    url = "",
    model = "",
}

local state = {
    cursor = nil,
    completion = nil,
    request = 0,
}

local ns = vim.api.nvim_create_namespace("llm")
local function clear_virt_text()
    vim.api.nvim_buf_clear_namespace(0, ns, 0, -1)
end
local function render_virt_text(cursor, text, lines)
    vim.api.nvim_buf_set_extmark(0, ns, cursor[1] - 1, cursor[2], {
        virt_text = { { text, "LLM" } },
        virt_text_pos = "inline",
        virt_lines = lines
    })
end

local spinner = require("util_spinner").new(function(frame)
    if not state.cursor then
        return
    end
    clear_virt_text()
    render_virt_text(state.cursor, frame)
end)

local function log_err(msg)
    vim.schedule(function()
        vim.notify("[LLM] " .. msg, vim.log.levels.ERROR)
    end)
end

local function split_cursor_line(cursor)
    local row, col = unpack(cursor)
    local current = vim.api.nvim_buf_get_lines(0, row - 1, row, false)[1] or ""
    local before = current:sub(1, col)
    local after = current:sub(col + 1)
    return before, after
end

local function split_buffer(cursor)
    local row = unpack(cursor)
    local before_cursor, after_cursor = split_cursor_line(cursor)

    local prefix = vim.api.nvim_buf_get_lines(0, 0, row - 1, false)
    prefix[#prefix + 1] = before_cursor

    local suffix = vim.api.nvim_buf_get_lines(0, row, -1, false)
    table.insert(suffix, 1, after_cursor)

    return table.concat(prefix, "\n"), table.concat(suffix, "\n")
end

function M.setup(opts)
    config.url = assert(opts.url, "url is required")
    config.model = assert(opts.model, "model is required")

    vim.keymap.set("i", "<C-Space>", M.request, { desc = "LLM completion" })
    vim.keymap.set("i", "<Tab>", function()
        if state.completion then
            vim.schedule(M.accept)
            return ""
        end
        return "<Tab>"
    end, { expr = true, desc = "Accept LLM completion" })

    vim.keymap.set("i", "<Esc>", function()
        if state.cursor then
            M.clear()
            return ""
        end
        return "<Esc>"
    end, { expr = true, desc = "Clear LLM completion" })

    vim.api.nvim_create_autocmd({
        "TextChangedI",
        "CursorMovedI",
        "InsertLeave",
    }, {
        group = vim.api.nvim_create_augroup("llm", { clear = true }),
        callback = M.clear,
    })

    vim.api.nvim_set_hl(0, "LLM", { link = "Comment" })
end

local function add_metadata(text)
    local commentstring = vim.bo.commentstring
    if not commentstring or not commentstring:find("%%s") then
        return text
    end

    local filename = vim.api.nvim_buf_get_name(0)
    if not filename then
        return text
    end

    return commentstring:gsub("%%s", function()
        return "file: " .. filename .. "\n\n"
    end) .. text
end

function M.request()
    M.clear()
    state.cursor = vim.api.nvim_win_get_cursor(0)

    local request = state.request
    local prefix, suffix = split_buffer(state.cursor)
    prefix = add_metadata(prefix)

    spinner.start()
    vim.system({
        "curl",
        "-s",
        config.url,
        "-d",
        vim.json.encode({
            model = config.model,
            prompt = prefix,
            suffix = suffix,
            stream = false,
            options = {
                num_predict = 256,
                num_ctx = 8192,
            },
        }),
    }, { text = true }, function(result)
        if request ~= state.request then
            return
        end

        if result.code ~= 0 then
            log_err("curl failed: " .. (result.stderr or ""))
            vim.schedule(M.clear)
            return
        end

        local ok, body = pcall(vim.json.decode, result.stdout)
        if not ok or type(body.response) ~= "string" then
            log_err("invalid response: " .. (result.stdout or ""))
            vim.schedule(M.clear)
            return
        end
        if body.response == "" then
            vim.schedule(M.clear)
            return
        end

        state.completion = body.response
        vim.schedule(function()
            spinner.stop()
            M.preview()
        end)
    end)
end

function M.preview()
    if not state.cursor or not state.completion then
        return
    end

    clear_virt_text()

    local lines = vim.split(state.completion, "\n", { plain = true })
    local virt_lines = {}
    for i = 2, #lines do
        virt_lines[#virt_lines + 1] = {
            { lines[i], "LLM" },
        }
    end

    render_virt_text(state.cursor, lines[1], virt_lines)
end

function M.accept()
    if not state.cursor or not state.completion then
        return
    end

    local row                         = unpack(state.cursor)
    local before_cursor, after_cursor = split_cursor_line(state.cursor)

    local lines                       = vim.split(state.completion, "\n", { plain = true })
    lines[1]                          = before_cursor .. lines[1]
    lines[#lines]                     = lines[#lines] .. after_cursor

    vim.api.nvim_buf_set_lines(0, row - 1, row, false, lines)

    local new_row = row + #lines - 1
    local new_col = #lines[#lines] - #after_cursor
    vim.api.nvim_win_set_cursor(0, { new_row, new_col })

    M.clear()
end

function M.clear()
    spinner.stop()
    clear_virt_text()
    state.cursor = nil
    state.completion = nil
    state.request = state.request + 1
end

return M
