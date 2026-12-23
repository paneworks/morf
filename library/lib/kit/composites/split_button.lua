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
local tokens = require("lib.kit.tokens")
local menu_button = require("lib.kit.composites.menu_button")

local M = {}

function M.make(spec)
  spec = spec or {}
  local H = spec.height or 34
  local AW = spec.arrow_width or 30
  local has_lines = tokens.extra("button") == "outline"
  local flat = press.has(spec, "flat")
  local show_divider = flat or not has_lines
  local MW = spec.width and (spec.width - AW - (show_divider and 1 or 0)) or nil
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
  menu_spec.placement = spec.placement or t.placement or "bottom"
  menu_spec.on_opened = function() model.send("opened") if spec.on_opened then spec.on_opened() end end
  menu_spec.on_closed = function(reason) model.send("closed") if spec.on_closed then spec.on_closed(reason) end end
  menu = menu_button.menu(menu_spec, function() return arrow end)
  local function keys(part)
    return function(_, _, modifiers, _, name) return model.send("key", part, name or "", modifiers or "").handled end
  end
  -- The halves, made again when what they show is set again; the caller's
  -- child taken out first.
  local shelf = ui.Item { visible = false }
  local tips = {}
  local function outer_r()
    local r = tokens.shape("button_radius") or 0
    local small = (tokens.shape("corner") or {}).small
    if r == 0 and small then r = small.radius or 0 end
    if press.has(spec, "pill") and r > 0 then return math.floor(H / 2) end
    return r
  end
  local function main_corners() local r = outer_r() return { r, 0, 0, r } end
  local function arrow_corners() local r = outer_r() return { 0, r, r, 0 } end
  local function halves()
    if spec.child then ui.reparent(spec.child, shelf) end
    if main then ui.destroy(main, true) end
    if arrow then ui.destroy(arrow, true) end
    main = press.make("button", { id = spec.id, variant = spec.variant, label = spec.label, icon = spec.icon,
      use_underline = spec.use_underline, child = spec.child, can_shrink = spec.can_shrink,
      corners = main_corners,
      width = MW, height = H, on_clicked = function() model.send("click", "main") end, on_activate = spec.on_activate,
      on_key_pressed = keys("main"), on_focus_changed = function(on) if on then model.send("focus", "main") end end,
      accessible_name = spec.accessible_name or spec.label })
    arrow = press.make("button", { id = spec.id and (spec.id .. "-arrow") or nil, variant = spec.variant,
      icon = function() return t.arrow_icon end, corners = arrow_corners, width = AW, height = H,
      checked = function() return menu.open_now:get() end,
      on_clicked = function() model.send("click", "arrow") end, on_key_pressed = keys("arrow"),
      on_focus_changed = function(on) if on then model.send("focus", "arrow") end end,
      accessible_name = spec.dropdown_tooltip or "More options" })
    if spec.tooltip then popup.tooltip(main, spec.tooltip) end
    if spec.dropdown_tooltip then popup.tooltip(arrow, spec.dropdown_tooltip) end
  end
  halves()
  local suggested = press.has(spec, "suggested")
  local destructive = press.has(spec, "destructive")
  local divider
  if flat then
    divider = ui.Item { width = tokens.hairline(), height = H,
      ui.Rect { width = tokens.hairline(), height = H - 12, anchors = { vertical_center = true },
        color = tokens.color("window_fg", 0.25) } }
  elseif show_divider then
    divider = ui.Rect { width = tokens.hairline(), height = H, color = function()
      if suggested then return tokens.color("accent_bg")():mix(tokens.color("accent_fg")(), 0.25) end
      if destructive then return tokens.color("destructive_bg")():mix(tokens.color("destructive_fg")(), 0.25) end
      return tokens.color("border")()
    end }
  end
  local row_props = { x = spec.x, y = spec.y, gap = 0, align = "center", main }
  if divider then row_props[#row_props + 1] = divider end
  row_props[#row_props + 1] = arrow
  row_props[#row_props + 1] = shelf
  node = ui.Row(row_props)
  local handle = { node = node, t = t, open = menu.open, close = menu.close, is_open = menu.is_open,
    toggle = menu.toggle, keys = menu.keys }
  function handle.focus(part) morf.focus.set(part == "arrow" and arrow or main, true) end
  function handle.direction() return t.direction end
  handle.get_direction = handle.direction
  function handle.set_direction(d) model.configure("direction", d) end
  handle.popup, handle.popdown = menu.open, function() menu.close("closed") end
  --- GtkButton's `activate`: the main half pressed and let go, as a click.
  function handle.activate() return control.activate(main) end
  function handle.get_menu_model() return spec.items end
  function handle.get_popover() return spec.popover end
  function handle.get_main() return main end
  -- AdwSplitButton's properties: the halves made again in their places.
  local KEY = { icon_name = "icon" }
  for _, k in ipairs { "label", "icon_name", "use_underline", "can_shrink", "child", "dropdown_tooltip" } do
    handle["get_" .. k] = function() return spec[KEY[k] or k] end
    handle["set_" .. k] = function(v)
      local old = spec.child
      spec[KEY[k] or k] = v
      if k == "child" and old and old ~= v then ui.reparent(old, shelf) end
      halves()
      ui.reparent(main, node)
      if divider then ui.reparent(divider, node) end
      ui.reparent(arrow, node)
      ui.reparent(shelf, node)
    end
  end
  -- A menu model or a popover, each in place of the other.
  local function opens(items, own)
    spec.items, spec.popover = items, own
    menu_spec.items, menu_spec.popover = items, own
    menu.reset()
  end
  function handle.set_menu_model(items) opens(items, nil) end
  function handle.set_popover(own) opens(nil, own) end
  require("lib.kit.props").keep(node, handle)
  return node, handle
end

return M
