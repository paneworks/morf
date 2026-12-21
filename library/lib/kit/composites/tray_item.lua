-- A desktop shell's tray item (the shell group's `tray_item`): a
-- StatusNotifier item in a bar -- a tray icon (the TrayItem archetype,
-- lib.kit.archetypes.tray_item); a press is `on_activated`, a middle press
-- `on_secondary_activated`, a right press opens the item's own menu (read
-- over the bus by lib.services.tray_menu) in a popover menu.
--
--     local node = composites.tray_item { address = ":1.42/StatusNotifierItem",
--       icon = function() return "volume_up" end, title = "Volume", on_activated = activate }
--
-- `size` (28) is the icon's square; a `child` (the item's own picture)
-- rides in its content, and `status` is the item's (`"active"`,
-- `"passive"`, `"needs_attention"`); `on_scrolled(delta, orientation)`
-- hears the wheel. Ids: `<id>`, `<id>-menu`.
local popup = require("lib.kit.archetypes.popup")
local widgets = require("lib.kit.widgets")

local M = {}

function M.make(spec)
  spec = spec or {}
  local node, ctl
  local function open_menu()
    if not spec.address then return end
    local menu = require("lib.services.tray_menu").for_item(spec.address)
    if not menu then return end
    local items = {}
    for _, entry in ipairs(menu.entries()) do
      if not entry.separator and entry.visible ~= false then
        items[#items + 1] = { label = entry.text, icon = entry.icon, enabled = entry.enabled,
          on_clicked = function() menu.click(tonumber(entry.id)) end }
      end
    end
    if #items == 0 then return end
    ctl.menu(true)
    popup.make("popover_menu", { id = spec.id and (spec.id .. "-menu") or nil, items = items, width = 220,
      padding = 4, root = spec.root, on_closed = function() ctl.menu(false) end }).open(node)
  end
  local t
  node, t, ctl = widgets.tray_icon { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    size = spec.size or 28, icon = spec.icon or "apps", title = spec.title or "Tray item",
    child = spec.child, status = spec.status, has_menu = spec.address ~= nil,
    on_activated = function() if spec.on_activated then spec.on_activated() end end,
    on_secondary_activated = spec.on_secondary_activated, on_scrolled = spec.on_scrolled,
    on_menu_requested = open_menu }
  return node, { node = node, open_menu = open_menu, t = t, ctl = ctl }
end

return M
