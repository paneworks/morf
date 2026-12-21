-- On-screen keyboards (the Keyboard archetype): lib.shell.osk's board --
-- its modes, pages, previews, alternates and repeats -- as a control the
-- skin draws: `background` (the board's ground), `key(key)` for each
-- key's face (the `key_face` lib.shell.osk describes), `preview()` and
-- `alternates()` for the grounds of the preview bubble and the
-- alternates strip, and `content`, where the keys go.
--
--     local node, kb = widgets.osk {
--       width = 900, mode = "full", numbers = false,
--       send = require("lib.shell.osk").sender(),   -- where keys go
--       on_struck = function(value, kind, mods) end, -- each one, as told
--     }
--     kb.mode:set("numbers")
--
-- The rest of `spec` is lib.shell.osk's options (`metrics`, `look`,
-- `active`, `on_pattern`, `touch`, `action`, `order`, `names`); `kb` is
-- its handle. `touch` hears every contact on the board, between its keys
-- too. `mode = "pin"` is a PIN pad: its keys `<id>.key.pin.letters.<place>`,
-- in `order()`'s places when given (lib.shell.osk's `PIN` names them).
local ui = require("morf.ui")
local desktop = require("lib.kit.archetypes.desktop")

local M = {}

function M.make(widget, spec)
  spec = spec or {}
  local osk = require("lib.shell.osk")
  local full = desktop.full(widget, spec)
  local kb
  full.on_struck = function(value, kind, mods)
    if kb then kb.struck(value, kind, mods) end
    if spec.on_struck then spec.on_struck(value, kind, mods) end
  end
  if spec.touch then
    full.on_touch_pressed, full.on_touch_moved = spec.touch.down, spec.touch.move
    full.on_touch_released, full.on_touch_canceled = spec.touch.up, spec.touch.cancel
  end
  local faces = {}
  local root, t, ctl, holder = desktop.make("Keyboard", widget, full, {
    builders = { key = true, preview = true, alternates = true },
    on_rebuild = function(builders) faces = builders end })
  local look = {}
  for k, v in pairs(spec.look or {}) do look[k] = v end
  if look.panel == nil then look.panel = "transparent" end
  kb = osk.new { width = spec.width or 900, mode = spec.mode, numbers = spec.numbers, prefix = spec.id,
    send = spec.send, metrics = spec.metrics, look = look, active = spec.active, on_pattern = spec.on_pattern,
    touch = spec.touch, action = spec.action, order = spec.order, names = spec.names,
    keyboard = { t = t, send = ctl.send, configure = ctl.configure },
    key_face = function(key) return faces.key and faces.key(key) end,
    preview_face = function() return faces.preview and faces.preview() end,
    alternates_face = function() return faces.alternates and faces.alternates() end }
  ui.reparent(kb.node, holder)
  if spec.width == nil then root.width = 900 end
  if spec.height == nil then root.height = kb.height end
  kb.control = ctl
  return root, kb, t
end

return M
