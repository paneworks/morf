-- AdwSplitButton: a primary action and, joined to it, an arrow that opens
-- a popover menu of the other ones (Press + Popup); its variants are a
-- button's (suggested, destructive, flat). The two halves are presses of
-- their own; what goes between them is morf-kit's SplitButton (split.rs):
-- Left and Right move between the halves (mirrored right to left), Alt+Down
-- or the arrow's own direction on the arrow opens the menu, Escape shuts it.
--
--     local node, split = composites.split_button {
--       id = "save", label = "Save", on_clicked = save, width = 140,
--       items = { { label = "Save As…", on_clicked = save_as } },
--       direction = "down", tooltip = "Save the file", dropdown_tooltip = "More ways to save",
--     }
--     split.open() split.close() split.focus("arrow") split.direction()
--
-- Without a `width` the main half is as wide as its `label`, `icon` or
-- `child` (a button_content), and the arrow 24 px; a `flat` one draws a
-- divider between the halves.
--
-- The menu is a menu button's (lib.kit.composites.menu_button: `items`,
-- `menu_width`, `on_opened`, `on_closed`; `menu_model` is `items`' other
-- name, `popover` a node shown instead of a menu); `icon_name` is
-- `icon`'s other name and `can_shrink` lets the main half elide.
-- `split.activate()` presses the main half as a click would, and
-- `split.popup()` / `split.popdown()` open and close the menu. `direction` (`"down"`, `"up"`,
-- `"left"`, `"right"`) sets where it opens and the arrow. Ids: `<id>`,
-- `<id>-arrow`, `<id>-menu`.
local ui = require("morf.ui")
local control = require("lib.kit.control")
local press = require("lib.kit.archetypes.press")
local popup = require("lib.kit.archetypes.popup")
local menu_button = require("lib.kit.composites.menu_button")

return function(spec)
  spec = spec or {}
  local H = spec.height or 34
  local AW = spec.arrow_width or 24
  local MW = spec.width and (spec.width - AW - 1) or nil
  local node, main, arrow, menu
  spec.icon = spec.icon or spec.icon_name
  spec.items = spec.items or spec.menu_model
  local model = control.headless("SplitButton", { direction = spec.direction, enabled = spec.enabled,
    on_clicked = function() if spec.on_clicked then spec.on_clicked() end end,
    on_toggle_menu = function(open) if open then menu.open() else menu.close("closed") end end,
    on_focus_part = function(part) morf.focus.set(part == "arrow" and arrow or main, true) end })
  local t = model.t
  local menu_spec = {}
  for k, v in pairs(spec) do menu_spec[k] = v end
  menu_spec.placement = spec.placement or t.placement
  menu_spec.on_opened = function() model.send("opened") if spec.on_opened then spec.on_opened() end end
  menu_spec.on_closed = function(reason) model.send("closed") if spec.on_closed then spec.on_closed(reason) end end
  menu = menu_button.menu(menu_spec, function() return node end)
  local function keys(part)
    return function(_, _, modifiers, _, name) return model.send("key", part, name or "", modifiers or "").handled end
  end
  main = press.make("button", { id = spec.id, variant = spec.variant, label = spec.label, icon = spec.icon,
    use_underline = spec.use_underline, child = spec.child, can_shrink = spec.can_shrink,
    width = MW, height = H, on_clicked = function() model.send("click", "main") end, on_activate = spec.on_activate,
    on_key_pressed = keys("main"), on_focus_changed = function(on) if on then model.send("focus", "main") end end,
    accessible_name = spec.accessible_name or spec.label })
  arrow = press.make("button", { id = spec.id and (spec.id .. "-arrow") or nil, variant = spec.variant,
    icon = function() return t.arrow_icon end, width = AW, height = H,
    on_clicked = function() model.send("click", "arrow") end, on_key_pressed = keys("arrow"),
    on_focus_changed = function(on) if on then model.send("focus", "arrow") end end,
    accessible_name = spec.dropdown_tooltip or "More options" })
  if spec.tooltip then popup.tooltip(main, spec.tooltip) end
  if spec.dropdown_tooltip then popup.tooltip(arrow, spec.dropdown_tooltip) end
  local flat = press.has(spec, "flat")
  local divider = flat and ui.Rect { width = 1, height = H - 12, y = 6,
    color = function() return require("lib.kit.tokens").color("window_fg")():alpha(0.3) end } or nil
  node = ui.Row { x = spec.x, y = spec.y, gap = flat and 0 or 1, main, divider, arrow }
  local handle = { node = node, t = t, open = menu.open, close = menu.close, is_open = menu.is_open,
    toggle = menu.toggle, keys = menu.keys }
  function handle.focus(part) morf.focus.set(part == "arrow" and arrow or main, true) end
  function handle.direction() return t.direction end
  function handle.set_direction(d) model.configure("direction", d) end
  handle.popup, handle.popdown = menu.open, function() menu.close("closed") end
  --- GtkButton's `activate`: the main half pressed and let go, as a click.
  function handle.activate() return control.activate(main) end
  function handle.get_menu_model() return spec.items end
  function handle.get_popover() return spec.popover end
  function handle.get_main() return main end
  return node, handle
end
