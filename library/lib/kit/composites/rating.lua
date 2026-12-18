-- Interactive star/icon rating control with hover preview and read-only support.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

local function get(v) if type(v) == "function" then return v() end return v end

return function(spec)
  spec = spec or {}
  local max_n = spec.max or 5
  local sz = spec.size or 24
  local gap = spec.gap or 4
  local read_only = spec.read_only == true
  local internal = morf.signal("kit.rating.val." .. tostring(spec), tonumber(spec.value) or 0)
  local hover_idx = morf.signal("kit.rating.hov." .. tostring(spec), 0)

  local function current()
    if type(spec.value) == "function" then return tonumber(spec.value()) or 0 end
    return internal:get()
  end

  local row = { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, gap = gap, align = "center" }
  for i = 1, max_n do
    row[#row + 1] = ui.MouseArea {
      id = spec.id and (spec.id .. "-star-" .. i) or nil,
      width = sz + 4, height = sz + 4,
      cursor = read_only and "default" or "pointer",
      accessible_role = "button", accessible_name = ("Rate %d of %d"):format(i, max_n),
      on_entered = function() if not read_only then hover_idx:set(i) end end,
      on_exited = function() if hover_idx:get() == i then hover_idx:set(0) end end,
      on_clicked = function()
        if read_only then return end
        internal:set(i)
        if spec.on_changed then spec.on_changed(i) end
      end,
      widgets.image {
        icon = function()
          local shown = hover_idx:get() > 0 and hover_idx:get() or current()
          return i <= shown and (spec.filled_icon or "star") or (spec.empty_icon or "star_border")
        end,
        pixel_size = sz, anchors = { center_in = true },
        color = function()
          local shown = hover_idx:get() > 0 and hover_idx:get() or current()
          if i <= shown then return tokens.color(spec.tone or "warning_bg")() end
          return tokens.color("window_fg")():alpha(style.dark() and 0.32 or 0.28)
        end,
      },
    }
  end

  local node = ui.Row(row)
  local handle = {
    node = node,
    value = current,
    set_value = function(v) internal:set(math.max(0, math.min(max_n, v))) end,
  }
  require("lib.kit.props").keep(node, handle)
  return node, handle
end
