-- On-screen displays (the Osd archetype): the volume, the brightness or
-- another level shown for a moment as it changes, then hidden; held while
-- the pointer is on it.
--
--     local node, t, ctl = widgets.level_osd { kind = "volume", maximum = 1.5 }
--     ctl.show("volume", 0.4, false)       -- kind, level, muted: a nil one stays
--
-- `width` (280) by `height` (56); it shows for `timeout` (1500) ms. The
-- skin draws `background`, `icon` (`spec.icon`, a name or a function of
-- the kind and whether it is muted, else one for `t.kind`), `track` and
-- `fill` (`t.fraction` of it; `t.over` past full), `value_label` and
-- `content`. It is there while `t.visible`; `ctl.hide()` hides it sooner.
-- Nodes in the spec's array part ride in `content`, over the drawing.
local desktop = require("lib.kit.archetypes.desktop")

local M = {}

function M.make(widget, spec)
  spec = spec or {}
  local full = desktop.full(widget, spec)
  local children = {}
  for i, child in ipairs(spec) do children[i] = child end
  local root, t, ctl = desktop.make("Osd", widget, full, { clock = "remaining", children = children,
    props = { width = spec.width or 280, height = spec.height or 56 } })
  if spec.visible == nil then root.visible = function() return t.visible end end
  ctl.show = function(kind, level, muted) ctl.send("show", kind, level, muted) end
  ctl.hide = function() ctl.send("hide") end
  return root, t, ctl
end

return M
