-- Project tree sidebar that follows the current file, plus a path winbar.
-- Marks changed files: against the base for files, and the files of the
-- commit for past versions (git:// buffers).
local M = {}

local git = require("git")

local ns = vim.api.nvim_create_namespace("project_tree")
local WIDTH = 40
local STATUS_HL = { M = "Changed", R = "Changed", A = "Added", ["?"] = "Added", D = "Removed" }

local state = {
    buf = nil,
    root = nil,
    rev = nil,            -- commit whose changes are marked, nil for the base
    tree = nil,           -- { path, children = { name -> node } }, children is nil for files
    current = nil,        -- path of the revealed file
    expanded = {},        -- dir path -> true
    changed = {},         -- path -> git status letter
    changed_dirs = {},    -- dir path -> true
    changed_only = false,
    nodes = {},           -- line -> node
}

-- ============================================================================
-- Model
-- ============================================================================
local function build(root)
    local tree = { path = "", children = {} }
    for _, file in ipairs(git.lines(root, { "ls-files", "--cached", "--others", "--exclude-standard" })) do
        local node = tree
        local parts = vim.split(file, "/", { plain = true })
        for i, part in ipairs(parts) do
            node.children[part] = node.children[part] or {
                name = part,
                path = node.path == "" and part or node.path .. "/" .. part,
                children = i < #parts and {} or nil,
            }
            node = node.children[part]
        end
    end
    return tree
end

local function find(path)
    local node = state.tree
    for part in path:gmatch("[^/]+") do
        node = node and node.children and node.children[part]
    end
    return node
end

local function ancestors(path)
    local dirs = {}
    local dir = vim.fs.dirname(path)
    while dir ~= "." and dir ~= "" do
        table.insert(dirs, dir)
        dir = vim.fs.dirname(dir)
    end
    return dirs
end

local function refresh_changed()
    state.changed = git.changed(state.root, state.rev)
    state.changed_dirs = {}
    for path in pairs(state.changed) do
        for _, dir in ipairs(ancestors(path)) do state.changed_dirs[dir] = true end
    end
end

local function set_context(root, rev)
    if root ~= state.root then state.tree, state.current = build(root), nil end
    if root ~= state.root or rev ~= state.rev then
        state.root, state.rev = root, rev
        refresh_changed()
    end
end

-- ============================================================================
-- View
-- ============================================================================
local function sorted_children(node)
    local children = vim.tbl_values(node.children)
    table.sort(children, function(a, b)
        if (a.children == nil) ~= (b.children == nil) then return a.children ~= nil end
        return a.name:lower() < b.name:lower()
    end)
    return children
end

-- The subdirectory of a directory that contains nothing else.
local function single_subdir(node)
    local name = node.children and next(node.children)
    local child = name and node.children[name]
    if child and child.children and next(node.children, name) == nil then return child end
end

local function visible(node)
    if not state.changed_only then return true end
    if node.children then return state.changed_dirs[node.path] end
    return state.changed[node.path] ~= nil
end

-- Lines of the expanded tree and the node of each line. Directory chains
-- (src/main/java/com/...) are shown as one line.
local function tree_lines()
    local lines, nodes = {}, {}
    local function add(node, depth)
        for _, child in ipairs(sorted_children(node)) do
            if visible(child) then
                local name = child.name
                local subdir = single_subdir(child)
                while subdir do
                    child, name = subdir, name .. "/" .. subdir.name
                    subdir = single_subdir(child)
                end
                local open = child.children and (state.changed_only or state.expanded[child.path])
                local icon = not child.children and "  " or open and "▾ " or "▸ "
                table.insert(lines, string.rep("  ", depth) .. icon .. name)
                table.insert(nodes, child)
                if open then add(child, depth + 1) end
            end
        end
    end
    add(state.tree, 0)
    return lines, nodes
end

local function decorate(lines, nodes)
    vim.api.nvim_buf_clear_namespace(state.buf, ns, 0, -1)
    for i, node in ipairs(nodes) do
        local status, hl
        if node.children then
            status, hl = state.changed_dirs[node.path] and "•", "ProjectTreeDir"
        else
            status, hl = state.changed[node.path], node.path == state.current and "ProjectTreeCurrent" or nil
        end
        vim.api.nvim_buf_set_extmark(state.buf, ns, i - 1, 0, {
            end_col = #lines[i],
            hl_group = hl,
            virt_text = status and { { " " .. status, STATUS_HL[status] or "Changed" } } or nil,
        })
    end
end

local function tree_win()
    if not state.buf then return nil end
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.api.nvim_win_get_buf(win) == state.buf then return win end
    end
end

local function render(cursor_path)
    local win = tree_win()
    if not win or not state.tree then return end

    local lines, nodes = tree_lines()
    vim.bo[state.buf].modifiable = true
    vim.api.nvim_buf_set_lines(state.buf, 0, -1, false, lines)
    vim.bo[state.buf].modifiable = false
    state.nodes = nodes
    decorate(lines, nodes)

    local header = " " .. vim.fs.basename(state.root)
    vim.wo[win].winbar = state.rev and header .. "  @" .. state.rev:sub(1, 7) or header
    cursor_path = cursor_path or state.current
    for i, node in ipairs(nodes) do
        if node.path == cursor_path then
            vim.api.nvim_win_set_cursor(win, { i, 0 })
            break
        end
    end
end

-- ============================================================================
-- Actions
-- ============================================================================
local function reveal(buf)
    local file = git.info(buf)
    if not file then return end
    if file.root == state.root and file.rev == state.rev and file.path == state.current then return end

    set_context(file.root, file.rev)
    if not find(file.path) then state.tree = build(file.root) end
    state.current = file.path
    state.expanded = {}
    for _, dir in ipairs(ancestors(file.path)) do state.expanded[dir] = true end
    render()
end

local function refresh()
    if not state.root then return end
    state.tree = build(state.root)
    refresh_changed()
    render()
end

local function activate()
    local node = state.nodes[vim.fn.line(".")]
    if not node then return end
    if node.children then
        state.expanded[node.path] = not state.expanded[node.path] or nil
        return render(node.path)
    end

    local path = state.rev and ("git://%s:%s"):format(state.rev, node.path) or state.root .. "/" .. node.path
    vim.cmd.wincmd("p")
    if vim.api.nvim_get_current_buf() == state.buf then vim.cmd("rightbelow vsplit") end
    vim.cmd.edit(vim.fn.fnameescape(path))
end

local function toggle_changed_only()
    state.changed_only = not state.changed_only
    render()
end

local function create_buf()
    state.buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_name(state.buf, "project-tree")
    vim.bo[state.buf].filetype = "projecttree"
    vim.bo[state.buf].modifiable = false
    for lhs, fn in pairs({ ["<CR>"] = activate, R = refresh, c = toggle_changed_only }) do
        vim.keymap.set("n", lhs, fn, { buffer = state.buf, nowait = true })
    end
end

function M.toggle()
    local win = tree_win()
    if win then return vim.api.nvim_win_close(win, false) end

    local buf = vim.api.nvim_get_current_buf()
    if not (state.buf and vim.api.nvim_buf_is_valid(state.buf)) then create_buf() end
    vim.cmd("topleft " .. WIDTH .. "vsplit")
    win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_buf(win, state.buf)
    for option, value in pairs({
        number = false, relativenumber = false, signcolumn = "no", statuscolumn = "",
        foldcolumn = "0", wrap = false, winfixwidth = true, cursorline = true, spell = false, list = false,
    }) do
        vim.wo[win][option] = value
    end

    local cwd_root = vim.fs.root(vim.fn.getcwd(), ".git")
    if not git.info(buf) and cwd_root then set_context(cwd_root, nil) end
    state.current = nil
    reveal(buf)
    render()
end

-- ============================================================================
-- Winbar
-- ============================================================================
-- Java source roots are shortened and packages dotted:
-- app/src/test/java/com/example/Foo.java -> app › test › com.example › Foo.java
local function path_parts(path)
    local module, kind, package, file = path:match("^(.-)src/(%a+)/java/(.-)/?([^/]+)$")
    if not module then return vim.split(path, "/", { plain = true }) end
    local parts = vim.split(module, "/", { trimempty = true })
    if kind ~= "main" then table.insert(parts, kind) end
    if package ~= "" then table.insert(parts, (package:gsub("/", "."))) end
    table.insert(parts, file)
    return parts
end

function M.winbar()
    local buf = vim.api.nvim_get_current_buf()
    local file = git.info(buf)
    if not file then
        local name = vim.api.nvim_buf_get_name(buf)
        return (name ~= "" and vim.bo[buf].buftype == "") and vim.fn.fnamemodify(name, ":~:.") or ""
    end
    local text = table.concat(path_parts(file.path), " › ")
    return file.rev and text .. "  @" .. file.rev:sub(1, 7) or text
end

-- ============================================================================
-- Setup
-- ============================================================================
function M.setup()
    vim.api.nvim_set_hl(0, "ProjectTreeDir", { link = "Directory", default = true })
    vim.api.nvim_set_hl(0, "ProjectTreeCurrent", { link = "Title", default = true })

    vim.o.winbar = "%<%{v:lua.require'project_tree'.winbar()}"

    local group = vim.api.nvim_create_augroup("ProjectTree", { clear = true })
    vim.api.nvim_create_autocmd("BufEnter", {
        group = group,
        callback = function(a)
            if a.buf ~= state.buf and tree_win() then reveal(a.buf) end
        end,
    })
    vim.api.nvim_create_autocmd({ "BufWritePost", "FocusGained" }, {
        group = group,
        callback = function()
            if tree_win() then refresh() end
        end,
    })
    vim.api.nvim_create_autocmd("User", {
        group = group,
        pattern = "GitBaseChanged",
        callback = function()
            if state.root and not state.rev then
                refresh_changed()
                render()
            end
        end,
    })

    vim.keymap.set("n", "<leader>e", M.toggle, { desc = "Project tree" })
end

return M
