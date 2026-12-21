-- Slide-over side sheet / inspector drawer anchored to left or right edge
-- of a root surface, with backdrop scrim, header bar, and Escape dismissal.
-- The sheet and its scrim lie over exactly the root's box, their outer
-- corners rounded to the `window_radius` token.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

local read = require("lib.kit.props").read

local M = {}

function M.make(spec)
  spec = spec or {}
  local SW = spec.width or 340
  local side = spec.side == "left" and "left" or "right"
  local open_sig = morf.signal("kit.side_sheet.open." .. tostring(spec), false)
  local sheet_root, mounted = nil, false

  local function close()
    if not open_sig:get() then return end
    open_sig:set(false)
    if sheet_root then morf.overlay.close(sheet_root) end
    if spec.on_closed then spec.on_closed() end
  end

  local function ensure()
    if mounted then return end
    mounted = true
    local HEADER_H = 50
    local body_content = type(spec.content) == "function" and spec.content(close) or spec.content
    -- The root's own box, which the sheet and its scrim lie exactly over.
    local function root_h()
      local h = spec.root and spec.root.layout_height or 0
      return h > 0 and h or 600
    end
    local function root_w()
      local w = spec.root and spec.root.layout_width or 0
      return w > 0 and w or 900
    end
    -- A window's corner, which the sheet's outer corners and the scrim keep inside.
    local function corner() return tokens.shape("window_radius") or 0 end
    local outer = side == "left" and { "top_left_radius", "bottom_left_radius" }
      or { "top_right_radius", "bottom_right_radius" }

    local panel = ui.Rect {
      id = spec.id and (spec.id .. "-panel") or nil,
      width = function() return math.min(SW, root_w()) end, height = root_h,
      x = function() return side == "left" and 0 or math.max(0, root_w() - SW) end,
      [outer[1]] = corner, [outer[2]] = corner,
      y = 0,
      color = tokens.color("dialog_bg"),
      border_width = 1, border_color = tokens.color("border"),
      shadow_color = function() return tokens.role("shade")():alpha(style.dark() and 0.45 or 0.18) end,
      shadow_blur = 24, shadow_offset_x = side == "left" and 4 or -4,
      clip = true,
      ui.Item { width = SW, height = HEADER_H,
        widgets.label { x = 18, anchors = { vertical_center = true }, text = spec.title or "Inspector",
          variant = "heading", width = SW - 68, elide = "right" },
        widgets.button { id = spec.id and (spec.id .. "-close") or nil, icon = "close",
          variant = "flat circular", width = 32, height = 32,
          anchors = { right = true, right_margin = 10, vertical_center = true },
          accessible_name = "Close sheet", on_clicked = close },
        ui.Rect { anchors = { left = true, right = true, bottom = true }, height = 1, color = tokens.color("border") } },
      ui.Item { y = HEADER_H, width = SW, height = function() return math.max(1, root_h() - HEADER_H) end,
        clip = true, body_content },
    }

    sheet_root = ui.Item {
      id = spec.id,
      width = root_w, height = root_h,
      shortcuts = { Escape = function() close() return true end },
      ui.MouseArea { anchors = { fill = true }, on_clicked = close,
        ui.Rect { anchors = { fill = true }, radius = corner, color = function()
          return tokens.role("scrim")():alpha(style.dark() and 0.36 or 0.22)
        end } },
      panel,
    }
  end

  local handle = {
    open = function()
      ensure()
      if open_sig:get() then return end
      open_sig:set(true)
      morf.overlay.open(sheet_root, {
        root = spec.root, anchor = spec.root, placement = "center", gap = 0, margin = 0,
        modal = true, escape = true, outside = false, dim = false,
        on_close = function()
          if open_sig:get() then
            open_sig:set(false)
            if spec.on_closed then spec.on_closed() end
          end
        end,
      })
      if spec.on_opened then spec.on_opened() end
    end,
    close = close,
    is_open = function() return open_sig:get() end,
  }
  return nil, handle
end

return M
