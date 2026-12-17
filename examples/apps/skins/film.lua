-- The skins page on a layer surface, 1440 x 900, for screenshots beside
-- halo's: `morf ipc call skins-set <skin> <scheme> <hue>` restyles it.
local morf = require("morf")
local ui = require("morf.ui")
morf.surface.namespace = "skins-film"
morf.surface.anchors = { top = true, left = true }
morf.surface.width, morf.surface.height = 1440, 900
morf.surface.layer = "top"
morf.surface.exclusive_zone = 0
morf.surface.keyboard_focus = "none"
local live = require("lib.kit.live")
live.start()
local tokens = require("lib.kit.tokens")
local w = require("lib.kit.widgets")
local page = require("page")
local root = ui.Rect { width = 1440, height = 900, color = tokens.role("surface") }
-- Display widgets keep the skin they were drawn in: the page is drawn
-- again in each skin switched to.
local body, header
local function draw_page()
  if body then ui.destroy(body, true) ui.destroy(header, true) end
  header = w.header_bar { width = 1440, height = 51, title = "skins", controls = false,
    start = { w.button { label = "Hive", variant = "flat" }, w.button { label = "Theme", variant = "suggested" } } }
  body = page.build(1440)
  body.y = 71
  ui.reparent(header, root)
  ui.reparent(body, root)
end
draw_page()
live.on_switch(draw_page)
page.ipc()
live.surface(root)
