-- A constructor for every widget of the contract (contract.lua), the same
-- in every theme: `widgets.switch { checked = on, on_toggled = set }`,
-- `widgets.scale { value = level, on_moved = set_level }`,
-- `widgets.label { text = "Title", variant = "title_2" }`.
--
-- An archetype's widget is its archetype with the settings that make it
-- what it is (lib.kit.archetypes.<archetype>), drawn by the theme's skin
-- for it; it returns its node, and what its archetype gives besides (a
-- popup returns its handle instead: it lives in the overlay layer; a text
-- field the input inside it; a collection, a navigation, a shell and a
-- canvas their handle). A display widget is the theme's skin of that name
-- (lib.kit.skin's `draw`); a composite or a shell group widget is its
-- module of lib.kit.composites.
local contract = require("lib.kit.contract")
local skin = require("lib.kit.skin")

local M = {}

local function archetype(name) return require("lib.kit.archetypes." .. name) end

-- How each archetype's widgets are made.
local MAKE = {
  Press = function(widget, spec) return archetype("press").make(widget, spec) end,
  Range = function(widget, spec) return archetype("range").make(widget, spec) end,
  Plane = function(widget, spec) return archetype("plane").make(widget, spec) end,
  Selection = function(widget, spec)
    if widget == "view_switcher_sidebar" and spec and spec.stack then
      return require("lib.kit.composites.view_switcher_sidebar")(spec)
    end
    return archetype("selection").make(widget, spec)
  end,
  Popup = function(widget, spec)
    if widget == "alert_dialog" and spec and spec.responses then return archetype("dialog").alert_dialog(spec) end
    if widget == "bottom_sheet" and spec and spec.sheet then return archetype("dialog").bottom_sheet(spec) end
    return archetype("popup").make(widget, spec)
  end,
  TextField = function(widget, spec) return archetype("text_field").make(widget, spec) end,
  Scroll = function(widget, spec) return archetype("scroll").make(widget, spec) end,
  Collection = function(widget, spec) return archetype("collection").make(widget, spec) end,
  Disclosure = function(widget, spec) return archetype("disclosure").make(widget, spec) end,
  Drag = function(widget, spec) return archetype("drag").make(widget, spec) end,
  Navigation = function(widget, spec)
    if widget == "carousel" then return archetype("navigation").carousel(spec) end
    if widget == "tab_view" then return archetype("navigation").tab_view(spec) end
    return archetype("navigation").make(widget, spec)
  end,
  Shell = function(widget, spec)
    if widget == "header_bar" then return archetype("shell").header_bar(spec) end
    if widget == "breakpoint_bin" or widget == "clamp" or widget == "multi_layout_view" then
      return archetype("adaptive")[widget](spec)
    end
    return archetype("shell").make(widget, spec)
  end,
  Canvas = function(widget, spec) return archetype("canvas").make(widget, spec) end,
  Dock = function(widget, spec) return archetype("dock").make(widget, spec) end,
}

for _, group in ipairs { "archetypes", "editor" } do
  for name, entry in pairs(contract[group]) do
    for _, widget in ipairs(entry.widgets) do
      local make = MAKE[name]
      M[widget.name] = function(spec) return make(widget.name, spec) end
    end
  end
end
for _, widget in ipairs(contract.display) do
  M[widget.name] = function(spec) return skin.draw(widget.name, spec) end
end
for _, group in ipairs { "composites", "shell" } do
  for _, widget in ipairs(contract[group]) do
    M[widget.name] = function(spec) return require("lib.kit.composites")[widget.name](spec) end
  end
end

--- AdwBin: an item holding its child.
function M.bin(spec) return require("morf.ui").Item(spec or {}) end

--- AdwResponseAppearance's and AdwDialogPresentationMode's values, and
--- adw_show_about_dialog (lib.kit.archetypes.dialog).
M.response_appearances = { "default", "suggested", "destructive" }
M.toggle = function(spec) return require("lib.kit.archetypes.selection").toggle(spec) end
M.dialog_presentation_modes = { "auto", "floating", "bottom_sheet" }
function M.show_about_dialog(root, fields) return require("lib.kit.archetypes.dialog").show_about_dialog(root, fields) end
function M.show_about_dialog_from_appdata(root, path, version, fields)
  return require("lib.kit.archetypes.dialog").show_about_dialog_from_appdata(root, path, version, fields)
end

--- AdwSpinnerPaintable: the theme's spinner as a picture, for wherever an
--- image goes (a status page's or an image's `paintable`, a button's
--- child): `size` (16), `active`, `color`.
function M.spinner_paintable(spec)
  spec = spec or {}
  return skin.draw("spinner", { id = spec.id, size = spec.size or spec.pixel_size or 16, active = spec.active,
    color = spec.color, accessible_name = spec.accessible_name })
end

--- AdwTabPage, for a tab view's `tabs` and `append`; AdwTabViewShortcuts' names.
function M.tab_page(spec) return require("lib.kit.archetypes.tabs").tab_page(spec) end
M.tab_view_shortcuts = require("lib.kit.archetypes.tabs").shortcuts

--- AdwToast, for a toast overlay's `add_toast`; AdwToastPriority's and
--- AdwBannerButtonStyle's values.
function M.toast(spec) return require("lib.kit.composites.toast_overlay").toast(spec) end
M.toast_priorities = { "normal", "high" }
--- AdwToolbarStyle: a toolbar view's `top_bar_style` and `bottom_bar_style`.
M.toolbar_styles = { "flat", "raised", "raised_border" }
M.banner_button_styles = { "default", "suggested" }

--- AdwSidebarItem and AdwSidebarSection, by Adw's names, for
--- `widgets.sidebar { sections = { ... } }`; AdwSidebarMode's values.
function M.sidebar_item(spec)
  local item = {}
  for k, v in pairs(spec or {}) do item[k] = v end
  item.label = item.label or item.title
  item.icon = item.icon or item.icon_name
  return item
end
--- AdwSidebarSection: `title`, `items`, `suffix`, `menu_model`; its
--- items change in place (`append`, `prepend`, `insert`, `remove`,
--- `remove_all`, `bind_model(list, create)`), and the sidebar it is in
--- shows them.
function M.sidebar_section(spec)
  local section = {}
  for k, v in pairs(spec or {}) do section[k] = v end
  section.items = section.items or {}
  local changed
  function section.attach(bump) changed = bump end
  local function touch() if changed then changed() end end
  local function bound() assert(not section.model, "sidebar_section: a model is bound") end
  function section.insert(item, position)
    bound()
    local n = #section.items
    position = (position == nil or position < 1 or position > n + 1) and n + 1 or position
    table.insert(section.items, position, item)
    touch()
  end
  function section.append(item) section.insert(item) end
  function section.prepend(item) section.insert(item, 1) end
  function section.remove(item)
    bound()
    for i, it in ipairs(section.items) do if it == item then table.remove(section.items, i) break end end
    touch()
  end
  function section.remove_all() bound() section.items = {} touch() end
  function section.get_item(i) return section.items[i] end
  function section.get_items() return section.items end
  function section.get_sidebar() return section.sidebar end
  --- Items made from `list` (a table, or a function read as a binding) by
  --- `create(entry)`, again whenever the list changes; nil unbinds.
  function section.bind_model(list, create)
    section.model = list
    if list == nil then return end
    morf.effect("kit.sidebar.section." .. tostring(section), function()
      local entries = type(list) == "function" and list() or list
      local items = {}
      for i, e in ipairs(entries or {}) do items[i] = create and create(e) or e end
      section.items = items
      touch()
    end)
  end
  if spec and spec.model then
    local list = spec.model
    section.model = nil
    section.bind_model(list, spec.create)
  end
  return section
end
M.sidebar_modes = { "sidebar", "page" }

--- GtkWidget's `activate`: a made press pressed and let go, as Space would.
function M.activate(node) return require("lib.kit.control").activate(node) end

--- AdwWrapBox and AdwClampScrollable (lib.kit.archetypes.adaptive).
function M.wrap_box(spec) return archetype("adaptive").wrap_box(spec) end
function M.clamp_scrollable(spec) return archetype("adaptive").clamp_scrollable(spec) end

return M
