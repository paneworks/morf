-- Top bar desktop shell example embedded by `examples/shell_demo.rs`.
local morf = require("morf")
local ui = require("morf.ui")
local app = require("lib.kit.app")
app.kit()
local tokens = require("lib.kit.tokens")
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

local accent_bg = tokens.color("accent_bg")
local accent_fg = tokens.color("accent_fg")
local card_bg = tokens.color("card_bg")
local text_fg = tokens.color("window_fg")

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

local function ws_pill(idx)
    return ui.Rect {
        width = 28,
        height = 24,
        radius = 8,
        color = function()
            return active_ws:get() == idx and accent_bg() or card_bg()
        end,
        ui.MouseArea {
            anchors = { fill = true },
            on_clicked = function() active_ws:set(idx) end,
            ui.Text {
                anchors = { center_in = true },
                text = tostring(idx),
                font_size = 12,
                font_weight = 600,
                color = function()
                    return active_ws:get() == idx and accent_fg() or text_fg()
                end,
            },
        },
    }
end

return ui.Rect {
    anchors = { fill = true },
    color = tokens.color("headerbar_bg"),
    border_color = tokens.color("border"),
    border_width = 1,
    ui.Row {
        anchors = { left = true, left_margin = 14, vertical_center = true },
        gap = 8,
        align = "center",
        ui.Text {
            text = shell_sys.hostname(),
            font_size = 13,
            font_weight = 700,
            color = text_fg,
        },
        ws_pill(1),
        ws_pill(2),
        ws_pill(3),
        ws_pill(4),
    },
    ui.Text {
        anchors = { right = true, right_margin = 16, vertical_center = true },
        text = function() return clock:get() end,
        font_size = 13,
        font_weight = 600,
        color = text_fg,
    },
}
