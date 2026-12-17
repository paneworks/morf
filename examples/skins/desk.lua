-- A desktop's bar on the appearance's skin, followed live (lib.kit.live).
--
--     MORF_SKIN=pixel morf examples/skins/desk.lua
local morf = require("morf")
local ui = require("morf.ui")
morf.surface.namespace = "skins-desk"
morf.surface.anchors = { top = true, left = true }
morf.surface.width, morf.surface.height = 1280, 44
morf.surface.layer = "top"
morf.surface.exclusive_zone = 44
morf.surface.keyboard_focus = "none"

local live = require("lib.kit.live")
live.start()
local tokens = require("lib.kit.tokens")
local w = require("lib.kit.widgets")

local root = ui.Rect { id = "desk", width = 1280, height = 44, color = tokens.role("surface_side"),
  w.button { x = 8, y = 6, width = 96, height = 32, label = "Apps" },
  w.label { x = 600, y = 12, text = "12:00", variant = "heading" },
  w.label { x = 1110, y = 12, text = "Wi-Fi" },
  w.switch { x = 1170, y = 6, checked = true },
}
live.surface(root)
