-- Interactive 2D vector drawing canvas composite with freehand pen, geometric
-- shapes, palette swatches, stroke thickness, undo/redo, and clear controls.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local floating_toolbar = require("lib.kit.composites.floating_toolbar").make
local overlay = require("lib.kit.composites.overlay").make
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

local PALETTE = { "accent", "error", "warning", "success", "info", "extra" }
local WIDTHS = { 2, 4, 7 }

local M = {}

function M.make(spec)
  spec = spec or {}
  local id = spec.id
  local items_sig = morf.signal("kit.drawcanvas.items." .. tostring(spec), spec.items or {
    { id = "demo-1", shape = "rect", x = 60, y = 80, w = 160, h = 96, label = "Sketch Frame", tone = "accent" },
    { id = "demo-2", shape = "ellipse", x = 280, y = 90, w = 120, h = 80, label = "Idea", tone = "success" },
    { id = "demo-3", shape = "line", points = { 220, 128, 250, 128, 280, 130 }, width = 3, tone = "warning", arrow = true },
  })
  local redo_stack = {}
  local tool_sig = morf.signal("kit.drawcanvas.tool." .. tostring(spec), spec.tool or "freehand")
  local tone_sig = morf.signal("kit.drawcanvas.tone." .. tostring(spec), spec.tone or "accent")
  local width_sig = morf.signal("kit.drawcanvas.width." .. tostring(spec), spec.stroke_width or 3)
  local serial = #(items_sig:get())

  local function push(item)
    redo_stack = {}
    local out = {}
    for i, it in ipairs(items_sig:get()) do out[i] = it end
    out[#out + 1] = item
    items_sig:set(out)
  end

  local function undo()
    local cur = items_sig:get()
    if #cur == 0 then return end
    local out = {}
    for i = 1, #cur - 1 do out[i] = cur[i] end
    redo_stack[#redo_stack + 1] = cur[#cur]
    items_sig:set(out)
  end

  local function redo()
    if #redo_stack == 0 then return end
    local item = table.remove(redo_stack)
    local out = {}
    for i, it in ipairs(items_sig:get()) do out[i] = it end
    out[#out + 1] = item
    items_sig:set(out)
  end

  local function clear()
    redo_stack = {}
    items_sig:set({})
  end

  local function on_drawn(tool, points)
    serial = serial + 1
    local tone = tone_sig:get()
    local sw = width_sig:get()
    if tool == "rect" or tool == "ellipse" then
      local x0, y0, x1, y1 = points[1], points[2], points[3], points[4]
      push { id = "draw-" .. serial, shape = tool, x = math.min(x0, x1), y = math.min(y0, y1),
        w = math.max(16, math.abs(x1 - x0)), h = math.max(16, math.abs(y1 - y0)), tone = tone }
    else
      push { id = "draw-" .. serial, shape = "line", points = points, width = sw, tone = tone,
        arrow = tool == "line" }
    end
  end

  local function on_moved(ids, dx, dy)
    local moved = {}
    for _, k in ipairs(ids) do moved[tostring(k)] = true end
    local out = {}
    for _, it in ipairs(items_sig:get()) do
      if moved[tostring(it.id)] then
        local c = {}
        for k, v in pairs(it) do c[k] = v end
        c.x, c.y = (it.x or 0) + dx, (it.y or 0) + dy
        if it.points then
          c.points = {}
          for i = 1, #it.points - 1, 2 do c.points[i], c.points[i + 1] = it.points[i] + dx, it.points[i + 1] + dy end
        end
        out[#out + 1] = c
      else
        out[#out + 1] = it
      end
    end
    items_sig:set(out)
  end

  local board, view = widgets.whiteboard { id = id and (id .. "-board") or nil, anchors = { fill = true },
    items = function() return items_sig:get() end,
    tool = function() return tool_sig:get() end,
    on_drawn = on_drawn, on_moved = on_moved }

  local swatches = { gap = 6, align = "center" }
  local function swatch_color(name)
    if name == "info" then return tokens.role("info") end
    if name == "extra" then return function() return tokens.color("accent_bg")():mix(tokens.color("error_bg")(), 0.45) end end
    return tokens.color(name .. "_bg")
  end
  for _, name in ipairs(PALETTE) do
    swatches[#swatches + 1] = ui.MouseArea { width = 22, height = 22, cursor = "pointer",
      accessible_role = "button", accessible_name = name,
      on_clicked = function() tone_sig:set(name) end,
      ui.Rect { anchors = { center_in = true }, width = 18, height = 18, radius = 9,
        color = swatch_color(name),
        border_width = function() return tone_sig:get() == name and 2 or 0 end,
        border_color = tokens.color("window_fg") } }
  end
  for _, w in ipairs(WIDTHS) do
    swatches[#swatches + 1] = ui.MouseArea { width = 24, height = 24, cursor = "pointer",
      accessible_role = "button", accessible_name = ("Width %d"):format(w),
      on_clicked = function() width_sig:set(w) end,
      ui.Rect { anchors = { fill = true }, radius = 12,
        color = function() return width_sig:get() == w and tokens.color("window_fg", 0.14)() or tokens.color("window_fg", 0)() end },
      ui.Rect { anchors = { center_in = true }, width = w + 4, height = w + 4, radius = (w + 4) / 2,
        color = tokens.color("window_fg") } }
  end
  local palette_bar = ui.Rect { height = 34,
    radius = function() local br = tokens.shape("button_radius") or 9 return br == 0 and 0 or 17 end,
    color = tokens.color("popover_bg"), border_width = 1, border_color = tokens.color("border"),
    shadow_color = function() return tokens.role("shade")():alpha(style.dark() and 0.34 or 0.12) end,
    shadow_blur = 8, shadow_offset_y = 2,
    width = function() return (swatches._row and swatches._row.layout_width or 180) + 20 end }
  local swatch_row = ui.Row(swatches)
  swatch_row.anchors = { center_in = true }
  swatches._row = swatch_row
  ui.reparent(swatch_row, palette_bar)

  local tools = floating_toolbar { id = id and (id .. "-tools") or nil, pill = true, items = {
    { icon = "draw", tooltip = "Freehand Pen", checked = function() return tool_sig:get() == "freehand" end,
      on_clicked = function() tool_sig:set("freehand") end },
    { icon = "pen_size_2", tooltip = "Arrow Line", checked = function() return tool_sig:get() == "line" end,
      on_clicked = function() tool_sig:set("line") end },
    { icon = "rectangle", tooltip = "Rectangle", checked = function() return tool_sig:get() == "rect" end,
      on_clicked = function() tool_sig:set("rect") end },
    { icon = "circle", tooltip = "Ellipse", checked = function() return tool_sig:get() == "ellipse" end,
      on_clicked = function() tool_sig:set("ellipse") end },
    { icon = "arrow_selector_tool", tooltip = "Select & Move", checked = function() return tool_sig:get() == "select" end,
      on_clicked = function() tool_sig:set("select") end },
    "separator",
    { icon = "undo", tooltip = "Undo", on_clicked = undo },
    { icon = "redo", tooltip = "Redo", on_clicked = redo },
    { icon = "delete_sweep", tooltip = "Clear Canvas", on_clicked = clear },
  } }

  local root = overlay { id = id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = spec.width or 680, height = spec.height or 380, child = board,
    overlays = {
      { node = tools, align = "top_center", margin = 12, z = 20 },
      { node = palette_bar, align = "bottom_center", margin = 12, z = 20 },
    } }
  ui.reparent(ui.Rect { anchors = { fill = true }, color = "transparent", z = 30,
    radius = function() return tokens.shape("card_radius") or 12 end,
    border_width = 1, border_color = tokens.color("border") }, root)

  local handle = { node = root, view = view, undo = undo, redo = redo, clear = clear,
    items = function() return items_sig:get() end, set_tool = function(t) tool_sig:set(t) end }
  require("lib.kit.props").keep(root, handle)
  return root, handle
end

return M
