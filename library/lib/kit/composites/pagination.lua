-- Numbered pagination strip (prev, page buttons with smart ellipsis, next).
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")
local props = require("lib.kit.props")
local read = props.read


local function page_slots(cur, total)
  if total <= 7 then
    local out = {}
    for i = 1, total do out[i] = i end
    return out
  end
  local out = { 1 }
  local lo = math.max(2, cur - 1)
  local hi = math.min(total - 1, cur + 1)
  if cur <= 3 then lo, hi = 2, 4 end
  if cur >= total - 2 then lo, hi = total - 3, total - 1 end
  if lo > 2 then out[#out + 1] = "…" end
  for i = lo, hi do out[#out + 1] = i end
  if hi < total - 1 then out[#out + 1] = "…" end
  out[#out + 1] = total
  return out
end

local M = {}

function M.make(spec)
  spec = spec or {}
  local page_changed = props.handler(spec, "on_page_changed", "on_changed")
  local total = math.max(1, tonumber(spec.total) or 1)
  local cur_sig = morf.signal("kit.pagination.cur." .. tostring(spec), math.max(1, math.min(total, tonumber(spec.page) or 1)))
  local H = spec.height or 34

  local function current()
    if type(spec.page) == "function" then return math.max(1, math.min(total, tonumber(spec.page()) or 1)) end
    return cur_sig:get()
  end

  local function go(p)
    p = math.max(1, math.min(total, p))
    if p == current() then return end
    cur_sig:set(p)
    if page_changed then page_changed(p) end
  end

  local strip = ui.Row { gap = 4, align = "center" }
  local built = {}

  local function rebuild()
    local c = current()
    props.untracked(function()
      for _, n in ipairs(built) do ui.destroy(n, true) end
      built = {}
      local prev_btn = widgets.button {
        id = spec.id and (spec.id .. "-prev") or nil,
        icon = "chevron_left", variant = "flat", width = H, height = H,
        enabled = c > 1, accessible_name = "Previous page",
        on_clicked = function() go(c - 1) end,
      }
      built[#built + 1] = prev_btn
      ui.reparent(prev_btn, strip)

      for _, slot in ipairs(page_slots(c, total)) do
        local node
        if slot == "…" then
          node = ui.Text { width = 26, height = H, text = "…", font_size = 13,
            color = tokens.color("window_fg", 0.5),
            horizontal_alignment = "center", vertical_alignment = "center" }
        else
          local is_cur = slot == c
          node = ui.MouseArea {
            id = spec.id and (spec.id .. "-page-" .. slot) or nil,
            width = H, height = H, cursor = "pointer",
            accessible_role = "button", accessible_name = "Page " .. slot,
            on_clicked = function() go(slot) end,
            ui.Rect { anchors = { fill = true },
              radius = function() return tokens.shape("button_radius") or 9 end,
              color = function()
                if is_cur then return tokens.color("accent_bg")() end
                return tokens.color("window_fg")():alpha(style.dark() and 0.06 or 0.04)
              end,
              border_width = style.high_contrast() and 1 or 0,
              border_color = tokens.color("border") },
            ui.Text { anchors = { fill = true }, text = tostring(slot), font_size = 13,
              font_weight = is_cur and 700 or 500,
              color = is_cur and tokens.color("accent_fg") or tokens.color("window_fg"),
              horizontal_alignment = "center", vertical_alignment = "center" },
          }
        end
        built[#built + 1] = node
        ui.reparent(node, strip)
      end

      local next_btn = widgets.button {
        id = spec.id and (spec.id .. "-next") or nil,
        icon = "chevron_right", variant = "flat", width = H, height = H,
        enabled = c < total, accessible_name = "Next page",
        on_clicked = function() go(c + 1) end,
      }
      built[#built + 1] = next_btn
      ui.reparent(next_btn, strip)
    end)
  end

  local root = ui.Item {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = function() return math.max(1, strip.layout_width or 200) end,
    height = H, strip,
  }
  morf.effect("kit.pagination.render." .. tostring(root), rebuild, { owner = root })

  local handle = { node = root, page = current, go = go }
  require("lib.kit.props").keep(root, handle)
  return root, handle
end

return M
