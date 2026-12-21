-- Top bar desktop shell example embedded by `examples/shell_demo.rs`: the
-- kit's Panel, Workspaces and label archetypes, drawn by the chosen skin.
local morf = require("morf")
local app = require("lib.kit.app")
app.kit()
local w = require("lib.kit.widgets")
local shell_sys = require("shell_sys")

morf.surface.namespace = "top-bar"
morf.surface.layer = "top"
morf.surface.anchors = { top = true, left = true, right = true }
morf.surface.width = 0
morf.surface.height = 38
morf.surface.exclusive_zone = 38
morf.surface.keyboard_focus = "none"

local clock = morf.shared("shell.clock", "00:00:00")
local active_ws = morf.signal("shell.ws", 1)

morf.ipc.workspace = function(n)
    local num = tonumber(n)
    if num then
        active_ws:set(num)
    end
    return active_ws:get()
end

morf.ipc.status = function()
    return {
        host = shell_sys.hostname(),
        workspace = active_ws:get(),
        clock = clock:get(),
    }
end

local bar = w.panel {
    id = "bar",
    edge = "top",
    size = 38,
    spacing = 10,
    start = {
        w.label { text = shell_sys.hostname(), variant = "heading" },
        w.workspace_indicator {
            id = "workspaces",
            count = 4,
            current = function() return active_ws:get() end,
            on_activated = function(i) active_ws:set(i) end,
        },
    },
    ["end"] = {
        w.label { text = function() return clock:get() end, variant = "numeric" },
    },
}

return bar
