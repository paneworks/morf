-- Quick-settings tiles (the QuickTile archetype): a toggle -- Wi-Fi,
-- Bluetooth, Do Not Disturb -- with, when it has details, an arrow that
-- opens them.
--
--     widgets.quick_tile {
--       icon = "wifi", title = "Wi-Fi", subtitle = "Home",
--       active = function() return on:get() end, has_detail = true,
--       on_toggled = function(v) on:set(v) end,
--       on_detail_toggled = function(open) end,
--     }
--
-- `width` (176) by `height` (56); the arrow is `detail_width` (40) at its
-- end, a press there opening and closing the details. The skin draws
-- `background`, `indicator` (its on mark, and the line before the arrow),
-- `icon`, `label` (`spec.title` over `spec.subtitle`), `detail` (the
-- arrow; `t.detail_hovered`) and `content`. Id: `<id>-detail`. A long press
-- on it is `on_long_pressed` (not a toggle).
local ui = require("morf.ui")
local desktop = require("lib.kit.archetypes.desktop")

local M = {}

function M.make(widget, spec)
  spec = spec or {}
  local full = desktop.full(widget, spec)
  full.detail_width = spec.detail_width or 40
  local root, t, ctl
  local arrow = ui.MouseArea { id = spec.id and (spec.id .. "-detail") or nil, z = 2, cursor = "pointer",
    anchors = { top = true, bottom = true, right = true }, width = full.detail_width,
    accessible_role = "button", accessible_name = "Details",
    on_entered = function() t.detail_hovered = true end,
    on_exited = function() t.detail_hovered = false end,
    on_clicked = function() ctl.send("detail") end }
  root, t, ctl = desktop.make("QuickTile", widget, full, { state = { detail_hovered = false },
    children = { arrow }, props = { width = spec.width or 176, height = spec.height or 56, cursor = "pointer" } })
  arrow.visible = function() return t.has_detail end
  return root, t, ctl
end

return M
