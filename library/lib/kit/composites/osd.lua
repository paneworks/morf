-- A desktop shell's on-screen display (the shell group's `osd`): the volume
-- or the brightness shown for a moment as it changes -- a level OSD (the
-- Osd archetype, lib.kit.archetypes.osd) over a surface, in its centre.
--
--     local node, osd = composites.osd { id = "volume", root = surface_root,
--       icon = function() return muted:get() and "volume_off" or "volume_up" end,
--       value = function() return level:get() end }    -- 0..1
--     osd.show()                                         -- for `timeout` ms (1500)
--
-- It stays while the pointer is on it. `width` (280), `kind` ("volume"),
-- `maximum`, `muted`, `anchor` and `placement` ("center"). The handle's
-- `show()`, `hide()`, `is_open()`, and `t` and `ctl`, the OSD's. Ids:
-- `<id>`, `<id>-level` (the OSD).
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local read = require("lib.kit.props").read

local M = {}

function M.make(spec)
  spec = spec or {}
  local W = spec.width or 280
  local function level() return tonumber(read(spec.value)) or 0 end
  local box = ui.Item { id = spec.id, width = W, height = 56 }
  local open = false
  local function shut()
    if not open then return end
    open = false
    morf.overlay.close(box)
  end
  local node, t, ctl = widgets.level_osd { id = spec.id and (spec.id .. "-level") or nil, width = W,
    kind = spec.kind or "volume", maximum = spec.maximum, muted = spec.muted, icon = spec.icon or "volume_up",
    level = level, timeout = spec.timeout or 1500, visible = true, on_hidden = shut }
  ui.reparent(node, box)
  local handle = { t = t, ctl = ctl }
  function handle.show()
    if not open then
      open = true
      morf.overlay.open(box, { root = spec.root, anchor = spec.anchor, placement = spec.placement or "center",
        focus = false, escape = false, outside = false, restore = false,
        on_close = function() open = false end })
    end
    ctl.show(nil, level(), nil)
  end
  function handle.hide() ctl.hide() shut() end
  function handle.is_open() return open end
  return nil, handle
end

return M
