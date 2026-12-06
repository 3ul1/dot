vim.api.nvim_create_autocmd("BufReadCmd", {
    pattern = "jdt://*",
    callback = function(ev)
        local client = vim.lsp.get_clients({ name = "jdtls" })[1]
        if not client then return end

        ---@diagnostic disable-next-line: param-type-mismatch
        client:request("java/classFileContents", { uri = ev.file }, function(err, result)
            if err or not result then return end

            vim.schedule(function()
                vim.bo[ev.buf].readonly = false
                vim.bo[ev.buf].modifiable = true

                vim.api.nvim_buf_set_lines(ev.buf, 0, -1, false, vim.split(result, "\n"))

                vim.bo[ev.buf].modifiable = false
                vim.bo[ev.buf].readonly = true
                vim.bo[ev.buf].filetype = "java"
                vim.bo[ev.buf].modified = false
            end)
        end)
    end,
})

return {
    cmd = function(dispatchers, config)
        local config_dir = vim.env.JDTLS_CONFIG_DIR
        if not config_dir or config_dir == "" then
            error("JDTLS_CONFIG_DIR environment variable is missing.")
        end
        local root_dir = config.root_dir or vim.fn.getcwd()
        local project_name = vim.fn.fnamemodify(root_dir, ":p:h:t")
        local data_dir = vim.fn.stdpath("cache") .. "/jdtls/" .. project_name

        local cmd = { "jdtls", "-configuration", config_dir, "-data", data_dir }

        return vim.lsp.rpc.start(cmd, dispatchers, {
            cwd = config.cmd_cwd,
            env = vim.tbl_extend("force", config.cmd_env or {},
                { JAVA_HOME = vim.fn.trim(vim.fn.system("/usr/libexec/java_home")) }),
            detached = config.detached,
        })
    end,
    filetypes = { "java" },
    root_markers = { "gradlew", "build.gradle", "mvnw", "pom.xml", ".git" },
    settings = {
        java = {
            project = {
                resourceFilters = {
                    "target",
                },
            },
        },
    },
    init_options = {
        extendedClientCapabilities = {
            classFileContentsSupport = true,
        },
    },
}
