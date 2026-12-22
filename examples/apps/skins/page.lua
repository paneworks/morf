-- halo's Theme page in morf: the style cards, the display rows and a
-- preview of the controls, every piece a kit widget, so each skin draws it
-- in its own way. `build(width)` returns the page and its height.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local appearance = require("lib.kit.appearance")
local packages = require("lib.kit.skin_package")
local skin = require("lib.kit.skin")

local M = {}

M.SKINS = { "adwaita", "pixel", "tsugumori", "material" }
M.HUES = { 210, 145, 185, 275, 40, 350, 15 }

local function accent(hue) return ("hsl(%d 65%% 50%%)"):format(math.floor(hue + 0.5) % 360) end

local hue = morf.signal("skins.hue", 210)
local fixed = morf.signal("skins.fixed", true)

-- halo's status pill: the tone's ink on its 13% tint, edged at 35%.
local function pill(text, role)
  local width = 20 + 8 * #text
  return ui.Rect { width = width, height = 22, radius = function() return tokens.shape("button_radius") or 0 end,
    color = tokens.role(role, 0.13), border_width = 1, border_color = tokens.role(role, 0.35),
    widgets.label { width = width, height = 22, text = text, variant = "caption", horizontal_alignment = "center",
      vertical_alignment = "center", color = tokens.role(role .. "_text") } }
end

-- A bordered set with a header band, as halo's `section.set`: the skin's
-- `section_mark` at its right, `caption` the words it may show.
local function section(id, title, caption, note, width, body_height, body)
  local head = ui.Row { x = 16, height = 40, gap = 6, align = "center",
    widgets.label { text = title, variant = "caption_heading" } }
  if note then ui.reparent(widgets.label { text = function() return "· " .. note() end, variant = "caption dim" }, head) end
  local band = ui.Rect { width = width, height = 40, color = tokens.role("surface_side"), head,
    ui.Rect { y = 39, width = width, height = 1, color = tokens.role("line") } }
  local mark = skin.find("section_mark")
  mark = type(mark) == "function" and mark { width = width, height = 39, title = title, caption = caption }
  if mark then ui.reparent(mark, band) end
  return widgets.box { id = id, variant = "card", width = width, height = 40 + body_height, band,
    ui.Item { y = 40, width = width, height = body_height, body } }
end

-- A skin's card: a small preview, its name and what it looks like.
local function card(entry, width)
  local inner = width - 34
  local cr = tokens.shape("card_radius") or 0
  local preview = widgets.box { variant = "view", x = 12, y = 12, width = inner, height = 110,
    radius = cr > 0 and math.max(3, cr - 6) or 0, clip = true,
    widgets.button { x = 14, y = 14, height = 28, label = "Overview", icon = "grid_view", variant = "flat" },
    widgets.label { x = 16, y = 54, text = "CPU", variant = "caption" },
    widgets.label { x = inner - 56, width = 40, horizontal_alignment = "right", y = 54, text = "68%",
      variant = "caption_heading" },
    (widgets.level_bar { x = 16, y = 80, width = inner - 32, value = 0.68 }) }
  local child = ui.Item { width = width, height = 210, preview,
    widgets.label { x = 18, y = 140, text = entry.name, variant = "heading" },
    widgets.label { x = 18, y = 170, width = width - 36, text = entry.about or "", variant = "caption dim", elide = "right" },
    (widgets.image { icon = "check", pixel_size = 18, x = width - 40, y = 140,
      visible = function() return appearance.get("skin") == entry.id end }) }
  return widgets.toggle_button { id = "skins-card-" .. entry.id, width = width, height = 210, variant = "flat",
    child = child, checked = function() return appearance.get("skin") == entry.id end,
    on_toggled = function(on) if on then appearance.override { skin = entry.id } end end,
    accessible_name = entry.name }
end

function M.build(width)
  local W = math.min(1280, width - 32)
  local x = math.floor((width - W) / 2)
  local root = ui.Column { x = x, y = 0, width = W, gap = 22 }

  local band = ui.Row { width = W, height = 52, gap = 10, align = "center",
    widgets.image { icon = "palette", pixel_size = 20 },
    (widgets.label { text = "Appearance", variant = "title_4" }) }
  ui.reparent(band, root)

  local entries = {}
  for _, p in ipairs(packages.list()) do
    for _, id in ipairs(M.SKINS) do if p.id == id and not p.problem then entries[#entries + 1] = p end end
  end
  local cw = math.floor((W - 32 - 16 * (#entries - 1)) / math.max(1, #entries))
  local cards = ui.Row { x = 16, y = 16, gap = 16 }
  for _, e in ipairs(entries) do ui.reparent(card(e, cw), cards) end
  ui.reparent(section("skins-style", "Style", "設定", nil, W, 242, cards), root)

  local function row(y, label, control)
    return ui.Row { x = 16, y = y, gap = 16, align = "center", height = 34,
      widgets.label { text = label, width = 110, variant = "body" }, (control) }
  end
  local schemes = widgets.toggle_group { id = "skins-scheme", item_width = 60, toggles = {
    widgets.toggle { name = "auto", label = "Auto" }, widgets.toggle { name = "light", label = "Light" },
    widgets.toggle { name = "dark", label = "Dark" } },
    active_name = function() return appearance.get("scheme") end,
    on_active_changed = function(_, name) appearance.override { scheme = name } end }
  local swatches = ui.Row { gap = 10, align = "center" }
  for _, h in ipairs(M.HUES) do
    ui.reparent(widgets.button { width = 26, height = 26, variant = "circular opaque", color = accent(h),
      accessible_name = accent(h), on_clicked = function() hue:set(h) appearance.override { seed = accent(h) } end },
      swatches)
  end
  local hues = ui.Row { gap = 14, align = "center", swatches,
    widgets.scale { id = "skins-hue", width = 560, height = 24, from = 0, to = 359, step = 1,
      value = function() return hue:get() end,
      on_moved = function(v) hue:set(v) appearance.override { seed = accent(v) } end, accessible_name = "Accent hue" },
    widgets.label { text = function() return ("%d°"):format(math.floor(hue:get() + 0.5)) end, variant = "numeric",
      width = 44 },
    (widgets.toggle_group { id = "skins-hue-mode", homogeneous = false, toggles = {
      widgets.toggle { name = "random", label = "Random on reload" }, widgets.toggle { name = "fixed", label = "Fixed" } },
      active_name = function() return fixed:get() and "fixed" or "random" end,
      on_active_changed = function(_, name) fixed:set(name == "fixed") end }) }
  local display = ui.Item { width = W, height = 170,
    row(18, "Color mode", schemes), row(66, "Accent hue", hues),
    row(114, "Interface zoom", (widgets.spin_button { value = 100, from = 70, to = 200, step = 5, width = 130,
      accessible_name = "Interface zoom" })) }
  ui.reparent(section("skins-display", "Display", "表示", nil, W, 170, display), root)

  local preview = ui.Row { x = 16, y = 16, gap = 10, align = "center",
    widgets.button { id = "skins-primary", label = "Primary", icon = "palette", variant = "suggested" },
    widgets.button { label = "Secondary" },
    widgets.button { label = "Ghost", variant = "flat" },
    widgets.button { label = "Danger", variant = "destructive" },
    widgets.toggle_button { label = "Selected", checked = true },
    widgets.button { label = "Filter", variant = "raised" },
    pill("ok", "good"), pill("warn", "warn"), pill("fail", "bad"),
    (widgets.level_bar { width = 110, value = 0.7 }) }
  local note = function()
    local skin = appearance.get("skin")
    return ("%s · %s · %d°"):format(skin, appearance.scheme(), math.floor(hue:get() + 0.5))
  end
  ui.reparent(section("skins-preview", "Preview", "操作", note, W, 66, preview), root)
  return root, 52 + 282 + 210 + 106 + 22 * 3
end

--- The header's navigation, as halo's: Hive and Theme, Theme shown.
function M.nav()
  return (widgets.inline_view_switcher { id = "skins-nav", item_width = 96, current = 2,
    items = { { label = "Hive", icon = "grid_view" }, { label = "Theme", icon = "palette" } } })
end

--- For scripts and tests: the skin, scheme and hue, set at once.
function M.ipc()
  morf.ipc["skins-set"] = function(skin, scheme, h)
    local fields = {}
    if skin and skin ~= "" then fields.skin = skin end
    if scheme and scheme ~= "" then fields.scheme = scheme end
    if h then hue:set(tonumber(h)) fields.seed = accent(tonumber(h)) end
    appearance.override(fields)
    return appearance.get("skin")
  end
end

return M
