-- Git integration built around three ideas:
--   * a base (`:GitBase`) that signs and the project tree compare against,
--   * read-only `git://<sha>:<path>` buffers for past versions,
--   * the window's location list as history (walked with [l and ]l).
local M = {}

local ns = vim.api.nvim_create_namespace("git")
local diff = vim.text.diff

local BLAME_COLUMN = "%{%v:lua.require'git'.blame_column()%}%s%=%l "
-- Commit lines start with the record separator (\30) so they can't be
-- mistaken for patch lines.
local LOG_ARGS = {
    "log", "--format=%x1e%H%x09%as %an: %s", "--no-merges",
    "--no-ext-diff", "--no-color", "--src-prefix=a/", "--dst-prefix=b/",
}

local state = {
    base = "HEAD",    -- as given to :GitBase
    show_old = false, -- render replaced and deleted lines inline
    base_text = {},   -- buf -> text the buffer is compared against
    hunks = {},       -- buf -> hunks of the last comparison
    timers = {},      -- buf -> debounce timer
    blame = {},       -- buf -> lnum -> { text, hl }
}

-- ============================================================================
-- Helpers
-- ============================================================================
local function git_cmd(args)
    return vim.list_extend({ "git", "-c", "core.quotepath=off" }, args)
end

local function run(root, args, stdin)
    local result = vim.system(git_cmd(args), { cwd = root, text = true, stdin = stdin }):wait()
    return result.code == 0 and result.stdout or nil
end

local function split_lines(text)
    if not text or text == "" then return {} end
    return vim.split((text:gsub("\n$", "")), "\n", { plain = true })
end

function M.lines(root, args)
    return split_lines(run(root, args))
end

-- { root, path, rev } of a file or git:// buffer (rev is nil for files).
function M.info(buf)
    local name = vim.api.nvim_buf_get_name(buf)
    local rev, path = name:match("^git://(%x+):(.+)$")
    local root
    if rev then
        root = vim.fs.root(vim.fn.getcwd(), ".git")
    elseif name ~= "" and vim.bo[buf].buftype == "" then
        root = vim.fs.root(name, ".git")
        path = root and name:sub(#root + 2)
    end
    return root and { root = root, path = path, rev = rev } or nil
end

local function buffer_text(buf)
    local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    if #lines == 1 and lines[1] == "" then return "" end
    return table.concat(lines, "\n") .. "\n"
end

-- A count of 0 means the start is the line before the hunk.
local function diff_hunks(old, new)
    local hunks = {}
    local indices = diff(old, new, {
        result_type = "indices",
        algorithm = "histogram",
        indent_heuristic = true,
        ignore_cr_at_eol = true,
    })
    for _, h in ipairs(indices) do
        table.insert(hunks, { old_start = h[1], old_count = h[2], new_start = h[3], new_count = h[4] })
    end
    return hunks
end

-- Maps a line of the new text to the same line in the old text.
local function to_old_line(hunks, lnum)
    local offset = 0
    for _, h in ipairs(hunks) do
        if h.new_count > 0 and lnum >= h.new_start and lnum < h.new_start + h.new_count then
            if h.old_count == 0 then return math.max(h.old_start, 1) end
            return h.old_start + math.min(lnum - h.new_start, h.old_count - 1)
        end
        local old_next = h.old_start + math.max(h.old_count, 1)
        local new_next = h.new_start + math.max(h.new_count, 1)
        if lnum < new_next then break end
        offset = old_next - new_next
    end
    return lnum + offset
end

local function resolve_base(root)
    if state.base == "HEAD" then return "HEAD" end
    local sha = run(root, { "merge-base", "HEAD", state.base })
    return sha and vim.trim(sha) or state.base
end

local function selection()
    local first, last = vim.fn.line("v"), vim.fn.line(".")
    vim.cmd("normal! " .. vim.keycode("<Esc>"))
    return { math.min(first, last), math.max(first, last) }
end

-- Files changed in commit `rev`, or between the base and the working tree:
-- { [path] = "M" | "A" | "D" | "R" | "?" }.
function M.changed(root, rev)
    local args = rev and { "show", "--format=", "--name-status", "-M", "--diff-merges=first-parent", rev }
        or { "diff", "--name-status", "-M", resolve_base(root) }
    local changed = {}
    for _, line in ipairs(M.lines(root, args)) do
        local status, old, new = line:match("^(%a)%d*\t([^\t]+)\t?(.*)$")
        if status then changed[new ~= "" and new or old] = status end
    end
    if not rev then
        for _, path in ipairs(M.lines(root, { "ls-files", "--others", "--exclude-standard" })) do
            changed[path] = "?"
        end
    end
    return changed
end

-- ============================================================================
-- Signs & old lines
-- ============================================================================
local function old_lines(base_lines, hunk, tab)
    local lines = {}
    for i = hunk.old_start, hunk.old_start + hunk.old_count - 1 do
        table.insert(lines, { { (base_lines[i] or ""):gsub("\t", tab), "GitOld" } })
    end
    return lines
end

local function update(buf)
    if not vim.api.nvim_buf_is_valid(buf) then return end
    vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    state.hunks[buf] = nil
    local base = state.base_text[buf]
    if not base then return end

    local hunks = diff_hunks(base, buffer_text(buf))
    local base_lines = split_lines(base)
    local line_count = vim.api.nvim_buf_line_count(buf)
    local tab = string.rep(" ", vim.bo[buf].tabstop)
    state.hunks[buf] = hunks

    local function mark(lnum, opts)
        opts.priority = 5
        lnum = math.min(math.max(lnum, 1), line_count)
        vim.api.nvim_buf_set_extmark(buf, ns, lnum - 1, 0, opts)
    end

    for _, h in ipairs(hunks) do
        if h.new_count == 0 then
            mark(h.new_start, { sign_text = h.new_start == 0 and "▔" or "▁", sign_hl_group = "GitSignDelete" })
        end
        for i = 0, h.new_count - 1 do
            mark(h.new_start + i, { sign_text = "█", sign_hl_group = i < h.old_count and "GitSignChange" or "GitSignAdd" })
        end
        if state.show_old and h.old_count > 0 then
            mark(h.new_start, {
                virt_lines = old_lines(base_lines, h, tab),
                virt_lines_above = h.new_count > 0 or h.new_start == 0,
            })
        end
    end
end

-- A file is compared to the base, a past version to its parent.
local function refresh_base(buf)
    local file = M.info(buf)
    if not file then return end
    if not (file.rev and state.base_text[buf]) then
        local rev = file.rev and file.rev .. "^" or resolve_base(file.root)
        state.base_text[buf] = run(file.root, { "show", rev .. ":" .. file.path })
    end
    update(buf)
end

local function schedule_update(buf)
    local timer = state.timers[buf] or assert(vim.uv.new_timer())
    state.timers[buf] = timer
    timer:stop()
    timer:start(200, 0, vim.schedule_wrap(function() update(buf) end))
end

local function jump_to_hunk(forward)
    if vim.wo.diff then return vim.cmd("normal! " .. (forward and "]c" or "[c")) end
    local lnum = vim.fn.line(".")
    local target
    for _, h in ipairs(state.hunks[vim.api.nvim_get_current_buf()] or {}) do
        local start = math.max(h.new_start, 1)
        if forward and start > lnum then
            target = start
            break
        end
        if not forward and start < lnum then target = start end
    end
    if target then
        vim.cmd("normal! m'")
        vim.api.nvim_win_set_cursor(0, { target, 0 })
    end
end

function M.toggle_old()
    state.show_old = not state.show_old
    for buf in pairs(state.base_text) do update(buf) end
end

-- ============================================================================
-- Blame column
-- ============================================================================
local function age(seconds)
    local days = seconds / 86400
    if days < 1 then return "now" end
    if days < 14 then return ("%dd"):format(days) end
    if days < 60 then return ("%dw"):format(days / 7) end
    if days < 730 then return ("%dm"):format(days / 30) end
    return ("%dy"):format(days / 365)
end

local function initials(author)
    local result = ""
    for word in author:gmatch("%S+") do
        if #result < 2 then result = result .. vim.fn.strcharpart(word, 0, 1):upper() end
    end
    return result
end

-- Parses `git blame --porcelain` into lnum -> { text, hl }.
local function parse_blame(out)
    local commits, lines, commit = {}, {}, nil
    local lnum
    for _, line in ipairs(split_lines(out)) do
        local sha, final = line:match("^(%x+) %d+ (%d+)")
        if sha and #sha == 40 then
            commits[sha] = commits[sha] or { sha = sha, author = "?", time = os.time() }
            commit, lnum = commits[sha], tonumber(final)
        elseif line:sub(1, 1) == "\t" then
            lines[lnum] = commit
        elseif commit then
            commit.author = line:match("^author (.*)$") or commit.author
            commit.time = tonumber(line:match("^author%-time (%d+)$")) or commit.time
        end
    end

    for sha, c in pairs(commits) do
        local seconds = os.time() - c.time
        c.text = ("%-3s%3s "):format(sha:match("^0+$") and "--" or initials(c.author), age(seconds))
        c.hl = seconds < 30 * 86400 and "GitBlameRecent" or "GitBlameOld"
    end
    return lines
end

local function load_blame(buf)
    local file = M.info(buf)
    if not file then return end
    local args = { "blame", "--porcelain", "-w", "-C", "-M", file.rev or "--contents=-", "--", file.path }
    local stdin = not file.rev and buffer_text(buf) or nil
    vim.system(git_cmd(args), { cwd = file.root, text = true, stdin = stdin }, function(result)
        if result.code ~= 0 then return end
        local lines = parse_blame(result.stdout)
        vim.schedule(function()
            state.blame[buf] = lines
            vim.cmd.redraw({ bang = true })
        end)
    end)
end

function M.blame_column()
    local blame = state.blame[vim.api.nvim_get_current_buf()]
    local commit = blame and vim.v.virtnum == 0 and blame[vim.v.lnum]
    if not commit then return string.rep(" ", 7) end
    return "%#" .. commit.hl .. "#" .. commit.text .. "%*"
end

function M.toggle_blame()
    if vim.wo.statuscolumn == BLAME_COLUMN then
        vim.wo.statuscolumn = ""
        return
    end
    vim.wo.statuscolumn = BLAME_COLUMN
    load_blame(vim.api.nvim_get_current_buf())
end

-- ============================================================================
-- git:// buffers
-- ============================================================================
local function read_git_buf(buf)
    local file = M.info(buf)
    if not file then return end
    vim.bo[buf].buftype = "nowrite"
    vim.bo[buf].swapfile = false
    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, M.lines(file.root, { "show", file.rev .. ":" .. file.path }))
    vim.bo[buf].modifiable = false
    vim.bo[buf].modified = false
    vim.b[buf].git_commit = vim.trim(run(file.root, { "show", "-s", "--format=%h %as %an: %s", file.rev }) or "")
    vim.bo[buf].filetype = vim.filetype.match({ filename = file.path, buf = buf }) or ""
end

-- ============================================================================
-- History: the window's location list
-- ============================================================================
-- Parses LOG_ARGS output into one entry per commit with the file's path and
-- the first changed line in that commit.
local function parse_log(out)
    local entries, entry = {}, nil
    for _, line in ipairs(split_lines(out)) do
        local sha, text = line:match("^\30(%x+)\t(.*)$")
        if sha then
            entry = { sha = sha, text = text }
            table.insert(entries, entry)
        elseif entry and not entry.lnum then
            entry.path = line:match("^%+%+%+ b/(.*)$") or entry.path
            local start = line:match("^@@ %-%S+ %+(%d+)")
            if start then entry.lnum = math.max(tonumber(start), 1) end
        end
    end
    return entries
end

-- Location list items for the commits that touched the file (or range).
local function history_items(buf, range)
    local file = M.info(buf)
    if not file then return vim.notify("Not a file in a git repository", vim.log.levels.WARN) end

    local args = vim.list_extend({}, LOG_ARGS)
    if range then
        -- Uncommitted edits shift lines; `git log -L` needs them as in HEAD.
        if not file.rev then
            local head = run(file.root, { "show", "HEAD:" .. file.path })
            local hunks = head and diff_hunks(head, buffer_text(buf)) or {}
            range = { to_old_line(hunks, range[1]), to_old_line(hunks, range[2]) }
        end
        vim.list_extend(args, { ("-L%d,%d:%s"):format(range[1], range[2], file.path), file.rev or "HEAD" })
    else
        vim.list_extend(args, { "-p", "-U0", "--follow", file.rev or "HEAD", "--", file.path })
    end

    local items = {}
    for _, entry in ipairs(parse_log(run(file.root, args))) do
        if entry.path then
            table.insert(items, {
                bufnr = vim.fn.bufadd(("git://%s:%s"):format(entry.sha, entry.path)),
                lnum = entry.lnum or 1,
                module = entry.sha:sub(1, 7),
                text = entry.text,
            })
        end
    end
    if #items == 0 then return vim.notify("No history", vim.log.levels.WARN) end
    return items, file
end

-- Newest first. For a file, the first item is the buffer itself, so [L
-- returns to it.
function M.open_history(range)
    local buf = vim.api.nvim_get_current_buf()
    local lnum = range and range[1] or vim.fn.line(".")
    local items, file = history_items(buf, range)
    if not items then return end
    if not file.rev then table.insert(items, 1, { bufnr = buf, lnum = lnum, text = "(working copy)" }) end
    vim.fn.setloclist(0, {}, " ", { title = "history: " .. file.path, items = items, context = { git_history = true } })
    vim.cmd.lopen()
end

-- Position of the current buffer in the window's history and its size.
local function history_position()
    local list = vim.fn.getloclist(0, { items = 0, context = 0 })
    if type(list.context) ~= "table" or not list.context.git_history then return end
    local buf = vim.api.nvim_get_current_buf()
    for i, item in ipairs(list.items) do
        if item.bufnr == buf then return i, #list.items end
    end
end

-- ============================================================================
-- Statusline
-- ============================================================================
function M.status()
    local parts = {}
    local commit = vim.b.git_commit
    if commit then
        local i, size = history_position()
        table.insert(parts, i and ("%s (%d/%d)"):format(commit, i, size) or commit)
    end
    if state.base ~= "HEAD" then table.insert(parts, "[base: " .. state.base .. "]") end
    return table.concat(parts, " ")
end

-- ============================================================================
-- Setup
-- ============================================================================
function M.setup()
    vim.api.nvim_set_hl(0, "GitSignAdd", { link = "Added", default = true })
    vim.api.nvim_set_hl(0, "GitSignChange", { link = "Changed", default = true })
    vim.api.nvim_set_hl(0, "GitSignDelete", { link = "Removed", default = true })
    vim.api.nvim_set_hl(0, "GitOld", { link = "Removed", default = true })
    vim.api.nvim_set_hl(0, "GitBlameRecent", { link = "Normal", default = true })
    vim.api.nvim_set_hl(0, "GitBlameOld", { link = "Comment", default = true })

    local group = vim.api.nvim_create_augroup("Git", { clear = true })
    local function autocmd(events, opts)
        opts.group = group
        vim.api.nvim_create_autocmd(events, opts)
    end

    autocmd("BufReadCmd", { pattern = "git://*", callback = function(a) read_git_buf(a.buf) end })
    autocmd({ "BufEnter", "BufWritePost", "FocusGained" }, { callback = function(a) refresh_base(a.buf) end })
    autocmd({ "TextChanged", "TextChangedI" }, {
        callback = function(a)
            if state.base_text[a.buf] then schedule_update(a.buf) end
        end,
    })
    autocmd("BufWinEnter", {
        callback = function(a)
            if vim.wo.statuscolumn == BLAME_COLUMN and not state.blame[a.buf] then load_blame(a.buf) end
        end,
    })
    autocmd("BufWritePost", {
        callback = function(a)
            if state.blame[a.buf] then load_blame(a.buf) end
        end,
    })
    autocmd("BufWipeout", {
        callback = function(a)
            if state.timers[a.buf] then state.timers[a.buf]:close() end
            state.timers[a.buf], state.base_text[a.buf], state.hunks[a.buf], state.blame[a.buf] = nil, nil, nil, nil
        end,
    })

    vim.api.nvim_create_user_command("GitBase", function(o)
        state.base = o.args ~= "" and o.args or "HEAD"
        for _, buf in ipairs(vim.api.nvim_list_bufs()) do
            local file = state.base_text[buf] and M.info(buf)
            if file and not file.rev then
                state.base_text[buf] = nil
                refresh_base(buf)
            end
        end
        vim.api.nvim_exec_autocmds("User", { pattern = "GitBaseChanged" })
    end, {
        nargs = "?",
        complete = function()
            return M.lines(vim.fn.getcwd(), { "for-each-ref", "--format=%(refname:short)", "refs/heads", "refs/remotes" })
        end,
    })

    vim.keymap.set("n", "]c", function() jump_to_hunk(true) end, { desc = "Next change" })
    vim.keymap.set("n", "[c", function() jump_to_hunk(false) end, { desc = "Previous change" })
    vim.keymap.set("n", "<leader>gh", function() M.open_history() end, { desc = "Git history (file)" })
    vim.keymap.set("x", "<leader>gh", function() M.open_history(selection()) end, { desc = "Git history (lines)" })
    vim.keymap.set("n", "<leader>gv", M.toggle_old, { desc = "Git show old lines" })
    vim.keymap.set("n", "<leader>gb", M.toggle_blame, { desc = "Git blame column" })
end

return M
