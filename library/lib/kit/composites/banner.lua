-- AdwBanner: a strip across the top of a page with a `title` (markup with
-- `use_markup`) and, when given, a button -- `button_style` "default" or
-- "suggested" (AdwBannerButtonStyle) -- that calls `on_button_clicked`; it
-- pours into view while `revealed` (a binding) says so, and drains away
-- again (Disclosure + Press). `title`, `button_label` and `button_style`
-- may be bindings: an empty or nil label hides the button. `use_underline`
-- underlines the button's mnemonic letter.
--
--     local node = composites.banner { id = "offline", width = 480, title = "You are offline",
--       button_label = "Retry", on_button_clicked = retry, revealed = function() return offline:get() end }
--
-- Ids: `<id>`, `<id>-button`.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")

local read = require("lib.kit.props").read
local serial = 0

local M = {}

function M.make(spec)
  spec = spec or {}
  local W_raw, H = spec.width or 480, spec.height or 46
  local function W() return read(W_raw) or 480 end
  -- Adw's properties, read and set again.
  local api = {}
  local given = {}
  for k, v in pairs(spec) do given[k] = v end
  if given.revealed == nil then given.revealed = true end
  spec = require("lib.kit.props").settable(given,
    { "title", "button_label", "button_style", "revealed", "use_markup" }, api)
  local function style()
    local s = read(spec.button_style) or "default"
    if s ~= "default" and s ~= "suggested" then error("no banner button style " .. tostring(s), 2) end
    return s
  end
  style()
  local clicked = spec.on_button_clicked
  local function label() local s = read(spec.button_label) return s ~= nil and s ~= "" and s or nil end
  local button, current
  do
    local function make(suggested, text)
      local b = widgets.button { id = spec.id and (spec.id .. "-button") or nil, use_underline = spec.use_underline,
        label = text, variant = suggested and "suggested" or nil, height = 34,
        on_clicked = function() if clicked then clicked() end end }
      return b
    end
    button = ui.Item { anchors = { right = true, right_margin = 8, vertical_center = true },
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
    end, { owner = button })
  end
  -- Centred symmetrically on wide strips; uses full left-of-button width when narrow.
  local function side_w()
    return (button and label()) and ((button.layout_width or 0) + 16) or 12
  end
  local function title_x()
    local w, s = W(), side_w()
    return (w - 2 * s >= 180) and s or 12
  end
  local function room()
    local w, s = W(), side_w()
    if w - 2 * s >= 180 then return math.max(80, w - 2 * s) end
    return math.max(80, w - 12 - s)
  end
  -- The title as words or as markup, whichever `use_markup` says.
  local function marked() return read(spec.use_markup) == true end
  local plain = widgets.label { x = title_x, anchors = { vertical_center = true }, variant = "heading", wrap = true,
    text = function() return not marked() and read(spec.title) or "" end, visible = function() return not marked() end,
    width = room, horizontal_alignment = "center" }
  local rich = widgets.label { x = title_x, anchors = { vertical_center = true }, variant = "heading", wrap = true,
    markup = function() return marked() and read(spec.title) or "" end, visible = marked,
    width = room, horizontal_alignment = "center" }
  local function title_h() return ((marked() and rich or plain).layout_height or 0) end
  local strip = ui.Rect { width = W, height = function() return math.max(H, title_h() + 24) end,
    color = function()
      local bg = tokens.color("window_bg")()
      local fg = tokens.color("window_fg")()
      return bg:mix(fg, 0.12)
    end,
    plain, rich, button,
    ui.Rect { anchors = { left = true, right = true, bottom = true }, height = tokens.hairline(),
      color = function()
        return require("lib.kit.style").high_contrast() and tokens.color("border")() or tokens.color("headerbar_shade")()
      end } }
  local node = widgets.revealer { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = W,
    expanded = function() return read(spec.revealed) ~= false end, content = strip, transition_type = "slide_down", accessible_role = "alert",
    accessible_name = function() return read(spec.title) end }
  api.node, api.button = node, button
  require("lib.kit.props").keep(node, api)
  return node, setmetatable(api, { __index = function(_, k) if k == "button_style" then return style() end end })
end

return M
