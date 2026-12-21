-- Backdrops (the Backdrop archetype): a wallpaper -- an image laid over
-- the output by its fit, under a dimming scrim.
--
--     widgets.wallpaper { source = "/usr/share/backgrounds/a.jpg", fit = "fill", dim = 0.2 }
--
-- Unless the configuration places it, it fills what it is in.
-- `source_width` and `source_height` say the image's size, read from the
-- image when left out. The skin draws `background` (round an image that
-- does not cover), `image` (`spec.source` at `t.x`, `t.y`,
-- `t.image_width` by `t.image_height`, tiled when `t.fit` is `"tile"`),
-- `scrim` (`t.dim`) and `content`, where the configuration's `children`
-- go. A screen reader passes over it unless `accessible_hidden` is false.
local ui = require("morf.ui")
local desktop = require("lib.kit.archetypes.desktop")

local M = {}
local value = desktop.value

function M.make(widget, spec)
  spec = spec or {}
  local full = desktop.full(widget, spec)
  full.children = nil
  if full.accessible_hidden == nil then full.accessible_hidden = true end
  local props = {}
  if spec.anchors == nil and spec.width == nil then props.anchors = { fill = true } end
  local probe = ui.Image { source = function() return value(spec.source) or "" end, opacity = 0,
    accessible_hidden = true }
  local root, t, ctl, holder = desktop.make("Backdrop", widget, full, { props = props,
    children = { probe, table.unpack(spec.children or {}) } })
  morf.effect("kit.backdrop.size." .. ctl.id, function()
    ctl.send("resize", root.layout_width or 0, root.layout_height or 0)
  end, { owner = holder })
  morf.effect("kit.backdrop.source." .. ctl.id, function()
    local w = value(spec.source_width) or probe.layout_width or 0
    local h = value(spec.source_height) or probe.layout_height or 0
    value(spec.source)
    ctl.send("source", w, h)
  end, { owner = holder })
  return root, t, ctl
end

return M
