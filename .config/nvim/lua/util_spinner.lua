local M = {}

local SPINNER_FRAMES = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }

function M.new(render)
    local timer = nil

    local function stop()
        if timer then
            timer:stop()
            timer:close()
            timer = nil
        end
    end

    local function start()
        stop()
        local t = assert(vim.uv.new_timer())
        timer = t

        local frame = 1
        render(SPINNER_FRAMES[frame])

        t:start(80, 80, vim.schedule_wrap(function()
            if t ~= timer then
                return
            end
            frame = frame % #SPINNER_FRAMES + 1
            render(SPINNER_FRAMES[frame])
        end))
    end

    return { start = start, stop = stop }
end

return M
