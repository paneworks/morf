-- Floating action button (FAB) with optional extended label and expandable
-- speed-dial secondary actions. Respects the active skin's shape and motion.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

local function get(v) if type(v) == "function" then return v() end return v end

local SIZES = { small = 40, normal = 52, large = 60 }
local ICON_SIZES = { small = 18, normal = 22, large = 26 }

return function(spec)
  spec = spec or {}
  local size_key = spec.size or "normal"
  local H = spec.height or SIZES[size_key] or 52
  local icon_sz = spec.icon_size or ICON_SIZES[size_key] or 22
  local variant = spec.variant or "suggested"
  local has_label = spec.label ~= nil and spec.label ~= ""
  local has_actions = type(spec.actions) == "table" and #spec.actions > 0
  local open = morf.signal("kit.fab.open." .. tostring(spec), false)

  local function fab_radius()
    local br = tokens.shape("button_radius") or 9
    if br == 0 then return 0 end
    local halo = tokens.extra("halo")
    if type(halo) == "table" and halo.round then
      return size_key == "large" and 20 or (size_key == "small" and 12 or 16)
    end
    if type(halo) == "table" and halo.lines then return br end
    return math.floor(H / 2)
  end

  local function bg_color(hovered, down)
    local fg = tokens.color("window_fg")()
    if variant == "osd" then
      local a = down and 0.90 or (hovered and 0.80 or 0.72)
      return morf.color("#000000"):alpha(a)
    elseif variant == "card" or variant == "surface" then
      local base = tokens.color("popover_bg")()
      if down then return base:mix(fg, 0.14) end
      if hovered then return base:mix(fg, 0.07) end
      return base
    elseif variant == "destructive" then
      local c = tokens.color("destructive_bg")()
      if down then return c:mix(morf.color("#000000"), 0.22) end
      if hovered then return c:mix(morf.color("#ffffff"), 0.10) end
      return c
    end
    local c = tokens.color("accent_bg")()
    if down then return c:mix(morf.color("#000000"), 0.22) end
    if hovered then return c:mix(morf.color("#ffffff"), 0.10) end
    return c
  end

  local function ink_color()
    if variant == "osd" then return morf.color("#ffffff") end
    if variant == "card" or variant == "surface" then return tokens.color("window_fg")() end
    if variant == "destructive" then return tokens.color("destructive_fg")() end
    return tokens.color("accent_fg")()
  end

  local label_node = has_label and widgets.label { text = spec.label, variant = "heading", color = ink_color } or nil
  local icon_node = widgets.image { icon = spec.icon or "add", pixel_size = icon_sz, color = ink_color }
  local icon_wrap = ui.Item { width = icon_sz, height = icon_sz,
    rotation = function() return (has_actions and open:get()) and 45 or 0 end,
    behavior = { rotation = { duration = 180, easing = "out_cubic" } }, icon_node }

  local inner
  if has_label then
    inner = ui.Row { anchors = { center_in = true }, gap = 8, align = "center", icon_wrap, label_node }
  else
    icon_wrap.anchors = { center_in = true }
    inner = icon_wrap
  end

  local function fab_width()
    if spec.width then return get(spec.width) end
    if has_label then return math.max(H + 24, (inner.layout_width or 0) + 34) end
    return H
  end

  local hovered = morf.signal("kit.fab.hov." .. tostring(spec), false)
  local down = morf.signal("kit.fab.down." .. tostring(spec), false)

  local plate = ui.Rect { anchors = { fill = true }, radius = fab_radius,
    color = function() return bg_color(hovered:get(), down:get()) end,
    border_width = function()
      if style.high_contrast() then return 2 end
      local halo = tokens.extra("halo")
      if type(halo) == "table" and (halo.square or halo.lines) then return 1 end
      return (variant == "card" or variant == "surface") and 1 or 0
    end,
    border_color = function()
      if style.high_contrast() then return tokens.color("window_fg")() end
      return tokens.color("border")()
    end,
    shadow_color = function()
      if style.high_contrast() then return morf.color("#000000"):alpha(0) end
      return morf.color("#000000"):alpha(style.dark() and 0.42 or 0.18)
    end,
    shadow_blur = function() return down:get() and 6 or 12 end,
    shadow_offset_y = function() return down:get() and 2 or 4 end,
    behavior = { color = { duration = 120, easing = "out_cubic" },
      shadow_blur = { duration = 120 }, shadow_offset_y = { duration = 120 } },
    inner }

  local btn = ui.MouseArea { id = spec.id, width = fab_width, height = H, cursor = "pointer",
    accessible_role = "button", accessible_name = spec.accessible_name or get(spec.label) or "Action",
    on_entered = function() hovered:set(true) end,
    on_exited = function() hovered:set(false) down:set(false) end,
    on_pressed = function() down:set(true) end,
    on_released = function() down:set(false) end,
    on_clicked = function()
      if has_actions then
        open:set(not open:get())
      elseif spec.on_clicked then
        spec.on_clicked()
      end
    end,
    plate }

  if not has_actions then
    for _, k in ipairs { "x", "y", "anchors", "visible", "z" } do if spec[k] ~= nil then btn[k] = spec[k] end end
    return btn, { node = btn, open = function() end, close = function() end, is_open = function() return false end }
  end

  -- Speed-dial stack rising above the main FAB.
  local dial_rows = { gap = 8, align = "end" }
  for i, act in ipairs(spec.actions) do
    local ah = 38
    local mini_label = act.label and ui.Rect { height = 28,
      radius = function() local br = tokens.shape("button_radius") or 9 return br == 0 and 0 or 8 end,
      color = tokens.color("popover_bg"), border_width = 1, border_color = tokens.color("border"),
      shadow_color = function() return morf.color("#000000"):alpha(style.dark() and 0.35 or 0.12) end,
      shadow_blur = 6, shadow_offset_y = 2,
      width = function() return math.max(48, (act._lbl and act._lbl.layout_width or 60) + 20) end } or nil
    if mini_label then
      act._lbl = widgets.label { anchors = { center_in = true }, text = act.label, variant = "caption_heading" }
      ui.reparent(act._lbl, mini_label)
    end
    local mini_btn = widgets.button { id = act.id or (spec.id and (spec.id .. "-action-" .. i) or nil),
      icon = act.icon or "add", width = ah, height = ah, variant = "circular raised",
      accessible_name = act.label or ("Action " .. i),
      on_clicked = function()
        open:set(false)
        if act.on_clicked then act.on_clicked() end
      end }
    local row_items = { gap = 8, align = "center" }
    if mini_label then row_items[#row_items + 1] = mini_label end
    row_items[#row_items + 1] = mini_btn
    dial_rows[#dial_rows + 1] = ui.Row(row_items)
  end

  local dial = ui.Column(dial_rows)
  local dial_wrap = ui.Item {
    visible = function() return open:get() end,
    opacity = function() return open:get() and 1 or 0 end,
    translate_y = function() return open:get() and 0 or 10 end,
    behavior = { opacity = { duration = 150, easing = "out_cubic" },
      translate_y = { duration = 160, easing = "out_cubic" } },
    width = function() return dial.layout_width or 0 end,
    height = function() return dial.layout_height or 0 end,
    dial }

  local root = ui.Column { x = spec.x, y = spec.y, anchors = spec.anchors, visible = spec.visible, z = spec.z or 20,
    gap = 10, align = "end",
    shortcuts = { Escape = function() if not open:get() then return false end open:set(false) return true end },
    dial_wrap, btn }

  local handle = {
    node = root,
    open = function() open:set(true) end,
    close = function() open:set(false) end,
    toggle = function() open:set(not open:get()) end,
    is_open = function() return open:get() end,
  }
  require("lib.kit.props").keep(root, handle)
  return root, handle
end
