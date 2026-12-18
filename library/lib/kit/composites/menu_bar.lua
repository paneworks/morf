-- Classic desktop menu bar (File, Edit, View, Help...) with hover-switch popovers.
local morf = require("morf")
local ui = require("morf.ui")
local popup = require("lib.kit.archetypes.popup")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

local function get(v) if type(v) == "function" then return v() end return v end

return function(spec)
  spec = spec or {}
  local H = spec.height or 34
  local menus = spec.menus or {}
  local active_idx = morf.signal("kit.menubar.active." .. tostring(spec), 0)
  local popups = {}
  local buttons = {}

  local function close_all()
    local cur = active_idx:get()
    if cur > 0 and popups[cur] then popups[cur].close() end
    active_idx:set(0)
  end

  local function open_index(i)
    local cur = active_idx:get()
    if cur == i then close_all() return end
    if cur > 0 and popups[cur] then popups[cur].close() end
    local entry = menus[i]
    if not entry then return end
    if not popups[i] then
      popups[i] = popup.make("popover_menu", {
        id = spec.id and (spec.id .. "-menu-" .. i) or nil,
        items = entry.items or {},
        width = entry.width or 210,
        placement = "bottom-start",
        gap = 4,
        on_closed = function()
          if active_idx:get() == i then active_idx:set(0) end
        end,
      })
    end
    active_idx:set(i)
    popups[i].open(buttons[i])
  end

  local row_children = { gap = 2, align = "center", x = 6, anchors = { vertical_center = true } }
  for i, entry in ipairs(menus) do
    local hov = morf.signal("kit.menubar.hov." .. i .. "." .. tostring(spec), false)
    local lbl = tostring(entry.label or "")
    local bw = math.max(46, math.ceil(((utf8 and utf8.len(lbl)) or #lbl) * 8.2) + 20)
    local btn = ui.MouseArea {
      id = entry.id or (spec.id and (spec.id .. "-item-" .. i) or nil),
      width = bw, height = H - 6, cursor = "pointer",
      accessible_role = "button", accessible_name = lbl,
      on_entered = function()
        hov:set(true)
        if active_idx:get() > 0 and active_idx:get() ~= i then open_index(i) end
      end,
      on_exited = function() hov:set(false) end,
      on_clicked = function() open_index(i) end,
      ui.Rect { anchors = { fill = true },
        radius = function() return math.min(tokens.shape("button_radius") or 6, 6) end,
        color = function()
          local fg = tokens.color("window_fg")()
          if active_idx:get() == i then return fg:alpha(style.dark() and 0.16 or 0.12) end
          if hov:get() then return fg:alpha(style.dark() and 0.09 or 0.07) end
          return fg:alpha(0)
        end },
      ui.Text { anchors = { fill = true }, text = lbl, font_size = 13, font_weight = 500,
        color = tokens.color("window_fg"), horizontal_alignment = "center", vertical_alignment = "center" },
    }
    buttons[i] = btn
    row_children[#row_children + 1] = btn
  end

  local bar = ui.Rect {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = spec.width or 420, height = H,
    radius = function() return math.min(tokens.shape("card_radius") or 8, 8) end,
    color = tokens.color("headerbar_bg"),
    border_width = 1, border_color = tokens.color("border"),
    ui.Row(row_children),
  }

  local handle = { node = bar, open = open_index, close = close_all, active = function() return active_idx:get() end }
  require("lib.kit.props").keep(bar, handle)
  return bar, handle
end
