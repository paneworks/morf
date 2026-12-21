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
-- canvas their handle; a shell archetype's widget what its module says). A
-- display widget is the theme's skin of that name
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
      return require("lib.kit.composites.view_switcher_sidebar").make(spec)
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
-- The shell's archetypes, each its module's `make`.
for name, file in pairs { Panel = "panel", AppDock = "app_dock", Launcher = "launcher", Workspaces = "workspaces",
  TrayItem = "tray_item", Notification = "notification", NotificationList = "notification_list", Osd = "osd",
  QuickTile = "quick_tile", AuthForm = "auth_form", Greeter = "greeter", Keyboard = "keyboard",
  WindowSwitcher = "window_switcher", Backdrop = "backdrop" } do
  MAKE[name] = function(widget, spec) return archetype(file).make(widget, spec) end
end

for _, group in ipairs { contract.archetypes(), contract.widgets.editor, contract.shell.archetypes } do
  for name, entry in pairs(group) do
    for _, widget in ipairs(entry.widgets) do
      local make = MAKE[name]
      if make then M[widget.name] = function(spec) return make(widget.name, spec) end end
    end
  end
end
-- A display widget's libadwaita properties, each with a getter and a setter
-- on its handle (`widgets.handle(node)`).
local props = require("lib.kit.props")
local SETTABLE = {
  avatar = { "text", "size", "show_initials", "icon_name", "custom_image" },
  status_page = { "title", "description", "icon_name", "paintable", "child" },
  shortcut_label = { "accelerator", "disabled_text" },
  window_title = { "title", "subtitle" },
  button_content = { "label", "icon_name", "use_underline", "can_shrink" },
}
for _, widget in ipairs(contract.widgets.display) do
  local fields = SETTABLE[widget.name]
  M[widget.name] = function(spec)
    if not fields then return skin.draw(widget.name, spec) end
    local s, api = props.settable(spec, fields)
    local node, a, b = skin.draw(widget.name, s)
    if widget.name == "avatar" then
      function api.draw_to_texture(scale)
        local now = {}
        for _, f in ipairs(fields) do now[f] = api["get_" .. f]() end
        return M.avatar_texture(now, scale)
      end
    end
    return props.keep(node, api), a, b
  end
end

--- The getters and setters of a widget made by the kit that returns only
--- its node (an avatar's `set_text`, a status page's `set_title`), or nil.
function M.handle(node) return props.handle(node) end
for _, widget in ipairs(contract.composites()) do
  M[widget.name] = function(spec) return require("lib.kit.composites")[widget.name](spec) end
end

--- AdwBin: an item holding its child.
function M.bin(spec)
  local ui = require("morf.ui")
  local s = {}
  for k, v in pairs(spec or {}) do if k ~= "child" then s[k] = v end end
  local node = ui.Item(s)
  local child
  local api = {}
  function api.get_child() return child end
  --- The child in place of the one before, which is taken out.
  function api.set_child(c)
    if child and child ~= c then props.shelve(node, child) end
    child = c
    if c then ui.reparent(c, node) end
  end
  api.set_child(spec and spec.child)
  return props.keep(node, api)
end

--- AdwResponseAppearance's and AdwDialogPresentationMode's values, and
--- adw_show_about_dialog (lib.kit.archetypes.dialog).
M.response_appearances = { "default", "suggested", "destructive" }
M.toggle = function(spec) return require("lib.kit.archetypes.selection").toggle(spec) end
M.dialog_presentation_modes = { "auto", "floating", "bottom_sheet" }
function M.show_about_dialog(root, fields) return require("lib.kit.archetypes.dialog").show_about_dialog(root, fields) end
function M.show_about_dialog_from_appdata(root, path, version, fields)
  return require("lib.kit.archetypes.dialog").show_about_dialog_from_appdata(root, path, version, fields)
end

--- adw_avatar_draw_to_texture: the avatar `spec` draws, made again at
--- `scale_factor` times its size, for wherever an image goes.
function M.avatar_texture(spec, scale_factor)
  local s = {}
  for k, v in pairs(spec or {}) do s[k] = v end
  s.size, s.id = (s.size or 32) * (scale_factor or 1), nil
  return skin.draw("avatar", s)
end
M.avatar_draw_to_texture = M.avatar_texture

--- AdwCssClassBinding: `class` among a widget's variants while the
--- source holds -- `source[property]` (a state table's field), a signal's
--- value, or `source()` -- the other way with `invert`. Its `variant` is a
--- binding to give the widget, after `base`:
---
---     local busy = widgets.bind_property_to_css_class(state, "busy", "dim", { base = "flat" })
---     widgets.button { label = "Go", variant = busy.variant }
---     busy.unbind()
function M.bind_property_to_css_class(source, property, class, options)
  options = options or {}
  local bound = morf.signal("kit.css_class." .. tostring(options) .. "." .. tostring(class), true)
  local b = {}
  local function holds()
    local v
    if type(source) == "function" then v = source()
    elseif type(source) == "table" and type(source.get) == "function" and property == nil then v = source:get()
    elseif source ~= nil then v = source[property] end
    if options.transform then v = options.transform(v) end
    if options.invert then return not v end
    return v and true or false
  end
  function b.variant()
    local base = options.base
    if type(base) == "function" then base = base() end
    base = base or ""
    if bound:get() and holds() then return base ~= "" and (base .. " " .. class) or class end
    return base
  end
  function b.unbind() bound:set(false) end
  function b.get_source() return source end
  function b.get_source_property() return property end
  function b.get_css_class() return class end
  function b.get_invert() return options.invert == true end
  --- AdwCssClassBindingFlags: "invert" when it holds the other way, else "default".
  function b.get_flags() return options.invert and "invert" or "default" end
  function b.get_target() return options.target end
  b.get_target_css_class = b.get_css_class
  return b
end
--- The _full form: a `transform(value)` and `invert`.
function M.bind_property_to_css_class_full(source, property, class, invert, transform, base)
  return M.bind_property_to_css_class(source, property, class, { invert = invert, transform = transform, base = base })
end
M.bind_property_to_css_class_with_closures = M.bind_property_to_css_class_full

--- AdwSpinnerPaintable: the theme's spinner as a picture, for wherever an
--- image goes (a status page's or an image's `paintable`, a button's
--- child): `size` (16), `active`, `color`.
function M.spinner_paintable(spec)
  spec = spec or {}
  local node = skin.draw("spinner", { id = spec.id, size = spec.size or spec.pixel_size or 16, active = spec.active,
    color = spec.color, accessible_name = spec.accessible_name })
  -- The widget it is drawn for, whose mapping started it in GTK.
  local widget = spec.widget
  return props.keep(node, { get_widget = function() return widget end, set_widget = function(w) widget = w end })
end

--- AdwTabPage, for a tab view's `tabs` and `append`; AdwTabViewShortcuts' names.
function M.tab_page(spec) return require("lib.kit.archetypes.tabs").tab_page(spec) end
M.tab_view_shortcuts = require("lib.kit.archetypes.tabs").shortcuts

--- AdwToast, for a toast overlay's `add_toast`; AdwToastPriority's and
--- AdwBannerButtonStyle's values.
function M.toast(spec) return require("lib.kit.composites.toast_overlay").toast(spec) end
--- The constructors Adw names apart: adw_toast_new_format,
--- adw_shortcuts_item_new_from_action, adw_spin_row_new_with_range and
--- adw_navigation_page_new_with_tag.
function M.toast_new_format(fmt, ...) return M.toast { title = fmt:format(...) } end
function M.shortcuts_item_new_from_action(title, action_name, spec)
  local s = { title = title, action_name = action_name }
  for k, v in pairs(spec or {}) do s[k] = v end
  return require("lib.kit.composites").shortcuts_item(s)
end
function M.spin_row_new_with_range(min, max, step, spec)
  local s = { from = min, to = max, step = step }
  for k, v in pairs(spec or {}) do s[k] = v end
  return require("lib.kit.composites").spin_row(s)
end
function M.navigation_page_new_with_tag(child, title, tag)
  return require("lib.kit.archetypes.navigation").page { child = child, title = title, tag = tag }
end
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
  return M.sidebar_item_api(item)
end
--- AdwSidebarItem's getters and setters on `item` (a plain table too): a
--- set shows in the sidebar it is in; `get_index`, `get_section` and
--- `get_section_index` place it once it is in one.
function M.sidebar_item_api(item)
  if item.set_title then return item end
  local function relayout()
    local sidebar = item.section and item.section.sidebar
    if sidebar and sidebar.relayout then sidebar.relayout() end
  end
  local ALSO = { title = "label", icon_name = "icon" }
  for _, k in ipairs { "title", "subtitle", "icon_name", "icon_paintable", "prefix", "suffix", "tooltip", "enabled",
    "visible", "use_underline", "title_lines", "subtitle_lines", "drag_motion_activate" } do
    item["get_" .. k] = function()
      local v = item[k]
      if v == nil and ALSO[k] then v = item[ALSO[k]] end
      if k == "enabled" or k == "visible" then return v ~= false end
      return v
    end
    item["set_" .. k] = function(v)
      item[k] = v
      if ALSO[k] then item[ALSO[k]] = v end
      relayout()
    end
  end
  item.get_section = item.get_section or function() return item.section end
  item.get_index = item.get_index or function() return 0 end
  item.get_section_index = item.get_section_index or function() return 0 end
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
  -- Its title, heading suffix and items' menu, set again: the sidebar it is
  -- in laid out again.
  for _, k in ipairs { "title", "suffix", "menu_model" } do
    section["get_" .. k] = function() return section[k] end
    section["set_" .. k] = function(v)
      section[k] = v
      local sidebar = section.sidebar
      if sidebar and sidebar.relayout then sidebar.relayout() end
    end
  end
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

-- A Lua archetype's widgets (lib.kit.archetype), as they are registered.
setmetatable(M, { __index = function(_, name) return require("lib.kit.archetype").widget(name) end })

return M
