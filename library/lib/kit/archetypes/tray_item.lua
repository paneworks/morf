-- Tray icons (the TrayItem archetype): a StatusNotifierItem in a bar. A
-- primary press activates it (or asks for its menu when it is only a
-- menu), a middle press is its secondary activation, a secondary press
-- asks for its menu, and the wheel scrolls it.
--
--     widgets.tray_icon {
--       icon = "network_wifi", title = "Network", status = "active", has_menu = true,
--       on_activated = function() end, on_menu_requested = function() open_menu() end,
--     }
--
-- `size` (28) square. The skin draws `background` (its hover and press
-- wash), `icon` (`spec.icon`), `badge` (while it needs attention) and
-- `content`, where a `child` the configuration gives goes.
-- `ctl.menu(open)` tells it its menu opened or closed.
local desktop = require("lib.kit.archetypes.desktop")

local M = {}

function M.make(widget, spec)
  spec = spec or {}
  local full = desktop.full(widget, spec)
  full.size, full.child = spec.size or 28, nil
  local root, t, ctl = desktop.make("TrayItem", widget, full, { children = { spec.child },
    props = { width = spec.width or full.size, height = spec.height or full.size, cursor = "pointer",
      accepted_buttons = { "left", "middle", "right" } } })
  ctl.menu = function(open) ctl.send("menu", open == true) end
  return root, t, ctl
end

return M
