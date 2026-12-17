-- AdwBanner: a strip across the top of a page with a `title` (markup with
-- `use_markup`) and, when given, a button -- `button_style` "default" or
-- "suggested" (AdwBannerButtonStyle) -- that calls `on_button_clicked`; it
-- pours into view while `revealed` (a binding) says so, and drains away
-- again (Disclosure + Press). `title`, `button_label` and `button_style`
-- may be bindings: an empty or nil label hides the button. `use_underline`
-- underlines the button's mnemonic letter.
--
--     local node = composites.banner { id = "offline", width = 480, title = "You are offline",
--       button_label = "Retry", on_button = retry, revealed = function() return offline:get() end }
--
-- Ids: `<id>`, `<id>-button`.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")

local function get(v) if type(v) == "function" then return v() end return v end
local serial = 0

return function(spec)
  spec = spec or {}
  local W, H = spec.width or 480, spec.height or 46
  local function style()
    local s = get(spec.button_style) or "default"
    if s ~= "default" and s ~= "suggested" then error("no banner button style " .. tostring(s), 2) end
    return s
  end
  style()
  local clicked = spec.on_button_clicked or spec.on_button
  local function label() local s = get(spec.button_label) return s ~= nil and s ~= "" and s or nil end
  local button, current
  if spec.button_label ~= nil then
    local function make(suggested, text)
      local b = widgets.button { id = spec.id and (spec.id .. "-button") or nil, use_underline = spec.use_underline,
        label = text, variant = suggested and "suggested" or nil, height = 34,
        on_clicked = function() if clicked then clicked() end end }
      return b
    end
    button = ui.Item { anchors = { right = true, right_margin = 6, vertical_center = true },
      width = function() return current and current.layout_width or 0 end,
      height = 34, visible = function() return label() ~= nil end }
    local shown_key
    serial = serial + 1
    morf.effect("kit.banner.button." .. serial, function()
      local key = style() .. "\0" .. tostring(label())
      if key == shown_key then return end
      shown_key = key
      if current then ui.destroy(current, true) current = nil end
      if label() then current = make(style() == "suggested", label()) ui.reparent(current, button) end
    end)
  end
  -- The title centred on the whole strip, kept clear of the button on
  -- both sides; a long one wraps and the strip grows to hold it.
  local function room()
    local side = (button and label()) and ((button.layout_width or 0) + 12) or 12
    return math.max(80, W - 2 * side)
  end
  local title = widgets.label { anchors = { center_in = true }, variant = "heading", wrap = true,
    text = not spec.use_markup and function() return get(spec.title) or "" end or nil,
    markup = spec.use_markup and function() return get(spec.title) or "" end or nil,
    width = room, horizontal_alignment = "center" }
  local strip = ui.Rect { width = W, height = function() return math.max(H, (title.layout_height or 0) + 24) end,
    color = function()
      local bg = tokens.color("window_bg")()
      return bg:mix(morf.color("#7d7d83"), 0.3)
    end,
    title, button }
  local revealed = spec.revealed
  if revealed == nil then revealed = true end
  local node = widgets.revealer { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = W,
    expanded = revealed, content = strip, transition_type = "slide_down", accessible_role = "alert",
    accessible_name = function() return get(spec.title) end }
  return node, setmetatable({ node = node, button = button },
    { __index = function(_, k) if k == "button_style" then return style() end end })
end
