-- Batteries-included infinite pan/zoom canvas composite: wraps the Canvas
-- archetype with a floating tool bar, floating zoom/fit pill, live minimap
-- overview, grid switcher, and floating action button to create items.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local canvas_arch = require("lib.kit.archetypes.canvas")
local floating_toolbar = require("lib.kit.composites.floating_toolbar").make
local floating_button = require("lib.kit.composites.floating_button").make
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

local read = require("lib.kit.props").read

local TONES = { "accent", "success", "warning", "info", "extra", "error" }

local M = {}

function M.make(spec)
  spec = spec or {}
  local id = spec.id
  local items_sig = morf.signal("kit.infcanvas.items." .. tostring(spec), spec.items or {
    { id = "card-1", x = 80, y = 90, w = 210, h = 110, label = "Architecture", tone = "accent" },
    { id = "card-2", x = 360, y = 70, w = 210, h = 110, label = "Motion & Polish", tone = "success" },
    { id = "card-3", x = 220, y = 260, w = 220, h = 100, label = "Infinite Canvas", tone = "warning" },
    { id = "card-4", x = 510, y = 240, w = 180, h = 100, label = "Floating UI", tone = "info" },
  })
  local tool_sig = morf.signal("kit.infcanvas.tool." .. tostring(spec), spec.tool or "select")
  local grid_sig = morf.signal("kit.infcanvas.grid." .. tostring(spec), spec.grid_kind or "dots")
  local minimap_sig = morf.signal("kit.infcanvas.minimap." .. tostring(spec), spec.show_minimap ~= false)
  local serial = #(items_sig:get())

  local function update_items(fn)
    local next_list = fn(items_sig:get())
    items_sig:set(next_list)
    if spec.on_items_changed then spec.on_items_changed(next_list) end
  end

  local view
  local function add_item(kind)
    serial = serial + 1
    local tone = TONES[((serial - 1) % #TONES) + 1]
    local cx, cy = 240, 180
    if view then
      local vw = view.t.width or 600
      local vh = view.t.height or 400
      cx, cy = view.to_world(vw / 2, vh / 2)
    end
    local jitter = ((serial * 29) % 70) - 35
    local item
    if kind == "ellipse" then
      item = { id = "node-" .. serial, shape = "ellipse", x = cx - 65 + jitter, y = cy - 45 + jitter, w = 130, h = 90,
        label = "Node " .. serial, tone = tone }
    elseif kind == "note" then
      item = { id = "note-" .. serial, shape = "rect", x = cx - 85 + jitter, y = cy - 55 + jitter, w = 170, h = 110,
        label = "Note " .. serial, tone = "warning" }
    else
      item = { id = "card-" .. serial, shape = "rect", x = cx - 95 + jitter, y = cy - 50 + jitter, w = 190, h = 100,
        label = "Card " .. serial, tone = tone }
    end
    update_items(function(list)
      local out = {}
      for i, it in ipairs(list) do out[i] = it end
      out[#out + 1] = item
      return out
    end)
    if view then view.select { item.id } end
    return item
  end

  local function delete_ids(ids)
    local gone = {}
    for _, k in ipairs(ids or {}) do gone[tostring(k)] = true end
    update_items(function(list)
      local out = {}
      for _, it in ipairs(list) do if not gone[tostring(it.id)] then out[#out + 1] = it end end
      return out
    end)
  end

  local function on_moved(ids, dx, dy)
    local moved = {}
    for _, k in ipairs(ids) do moved[tostring(k)] = true end
    update_items(function(list)
      local out = {}
      for _, it in ipairs(list) do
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
      return out
    end)
  end

  local function on_resized(item_id, x, y, w, h)
    update_items(function(list)
      local out = {}
      for _, it in ipairs(list) do
        if tostring(it.id) == tostring(item_id) then
          local c = {}
          for k, v in pairs(it) do c[k] = v end
          c.x, c.y, c.w, c.h = x, y, w, h
          out[#out + 1] = c
        else
          out[#out + 1] = it
        end
      end
      return out
    end)
  end

  local function on_drawn(tool, points)
    serial = serial + 1
    local tone = TONES[((serial - 1) % #TONES) + 1]
    local item
    if tool == "rect" or tool == "ellipse" then
      local x0, y0, x1, y1 = points[1], points[2], points[3], points[4]
      item = { id = "shape-" .. serial, shape = tool, x = math.min(x0, x1), y = math.min(y0, y1),
        w = math.max(24, math.abs(x1 - x0)), h = math.max(24, math.abs(y1 - y0)), label = "Shape " .. serial, tone = tone }
    else
      item = { id = "stroke-" .. serial, shape = "line", points = points, width = 2.5, tone = tone }
    end
    update_items(function(list)
      local out = {}
      for i, it in ipairs(list) do out[i] = it end
      out[#out + 1] = item
      return out
    end)
  end

  -- Minimap overlay built over the live canvas state.
  local MM_W, MM_H = 156, 102
  local function build_minimap(v)
    local t = v.t
    local function bounds()
      local x0, y0, x1, y1 = t.view_x or 0, t.view_y or 0,
        (t.view_x or 0) + (t.width or 400) / math.max(0.01, t.zoom_x or 1),
        (t.view_y or 0) + (t.height or 300) / math.max(0.01, t.zoom_y or 1)
      for _, it in ipairs(items_sig:get()) do
        local ix, iy, iw, ih = canvas_arch.box(it)
        x0, y0 = math.min(x0, ix - 40), math.min(y0, iy - 40)
        x1, y1 = math.max(x1, ix + iw + 40), math.max(y1, iy + ih + 40)
      end
      return x0, y0, math.max(100, x1 - x0), math.max(80, y1 - y0)
    end
    local function map_pt(wx, wy)
      local bx, by, bw, bh = bounds()
      local sc = math.min((MM_W - 12) / bw, (MM_H - 12) / bh)
      local ox = (MM_W - bw * sc) / 2
      local oy = (MM_H - bh * sc) / 2
      return ox + (wx - bx) * sc, oy + (wy - by) * sc, sc
    end
    local items_layer = ui.Item { anchors = { fill = true } }
    local mini_nodes = {}
    morf.effect("kit.infcanvas.minimap." .. tostring(items_layer), function()
      for _, n in ipairs(mini_nodes) do ui.destroy(n, true) end
      mini_nodes = {}
      for _, it in ipairs(items_sig:get()) do
        local ix, iy, iw, ih = canvas_arch.box(it)
        local function mini_color()
          local tone = it.tone or "accent"
          if tone == "info" then return tokens.role("info", 0.75)() end
          if tone == "extra" then return tokens.color("accent_bg", 0.6)() end
          return tokens.color(tone .. "_bg", 0.75)()
        end
        local r = ui.Rect {
          x = function() local mx = map_pt(ix, iy) return mx end,
          y = function() local _, my = map_pt(ix, iy) return my end,
          width = function() local _, _, sc = map_pt(ix, iy) return math.max(3, iw * sc) end,
          height = function() local _, _, sc = map_pt(ix, iy) return math.max(3, ih * sc) end,
          radius = 2,
          color = mini_color }
        mini_nodes[#mini_nodes + 1] = r
        ui.reparent(r, items_layer)
      end
    end, { owner = items_layer })

    local viewport = ui.Rect {
      x = function() local mx = map_pt(t.view_x or 0, t.view_y or 0) return mx end,
      y = function() local _, my = map_pt(t.view_x or 0, t.view_y or 0) return my end,
      width = function()
        local _, _, sc = map_pt(0, 0)
        return math.max(8, ((t.width or 400) / math.max(0.01, t.zoom_x or 1)) * sc)
      end,
      height = function()
        local _, _, sc = map_pt(0, 0)
        return math.max(8, ((t.height or 300) / math.max(0.01, t.zoom_y or 1)) * sc)
      end,
      radius = 2, color = tokens.color("accent_bg", 0.14), border_width = 1.5, border_color = tokens.color("accent_bg") }

    return ui.Rect { id = id and (id .. "-minimap") or nil, width = MM_W, height = MM_H, clip = true,
      visible = function() return minimap_sig:get() end,
      radius = function() return math.min(12, tokens.shape("card_radius") or 12) end,
      color = tokens.color("popover_bg", 0.92), border_width = 1, border_color = tokens.color("border"),
      shadow_color = function() return tokens.role("shade")():alpha(style.dark() and 0.32 or 0.12) end,
      shadow_blur = 8, shadow_offset_y = 2,
      items_layer, viewport,
      ui.MouseArea { anchors = { fill = true }, cursor = "pointer", on_clicked = function(_, _, x, y)
        local bx, by, bw, bh = bounds()
        local sc = math.min((MM_W - 12) / bw, (MM_H - 12) / bh)
        local ox, oy = (MM_W - bw * sc) / 2, (MM_H - bh * sc) / 2
        local wx, wy = bx + (x - ox) / sc, by + (y - oy) / sc
        v.center_on(wx, wy)
      end } }
  end

  local canvas_node
  canvas_node, view = widgets.zoomable_canvas { id = id and (id .. "-canvas") or nil, anchors = { fill = true },
    items = function() return items_sig:get() end,
    tool = function() return tool_sig:get() end,
    zoom_readout = false,
    show_grid = false,
    grid = spec.grid or 24, snap = spec.snap == true,
    on_moved = on_moved, on_resized = on_resized, on_drawn = on_drawn, on_deleted = delete_ids }

  -- Dynamic grid layer supporting dots, lines, crosses, or none.
  local grid_holder = ui.Item { anchors = { fill = true }, z = -1 }
  local active_grid
  morf.effect("kit.infcanvas.grid." .. tostring(grid_holder), function()
    if active_grid then ui.destroy(active_grid, true) active_grid = nil end
    local kind = grid_sig:get()
    if kind == "none" then return end
    active_grid = canvas_arch.grid(view.t, { kind = kind, base = 24, lo = 16, hi = 48,
      stroke_width = kind == "dots" and 2 or 1,
      stroke_color = function()
        local fg = tokens.color("window_fg")()
        local a = kind == "dots" and (style.dark() and 0.14 or 0.20) or (style.dark() and 0.06 or 0.08)
        return fg:alpha(style.high_contrast() and 0.35 or a)
      end })
    ui.reparent(active_grid, grid_holder)
  end, { owner = grid_holder })
  ui.reparent(grid_holder, canvas_node)

  -- Floating top toolbar for tools, grid mode, and deleting selected items.
  local toolbar = floating_toolbar { id = id and (id .. "-toolbar") or nil, pill = true, items = {
    { id = id and (id .. "-tool-select") or nil, icon = "arrow_selector_tool", tooltip = "Select (V)",
      checked = function() return tool_sig:get() == "select" end, on_clicked = function() tool_sig:set("select") end },
    { id = id and (id .. "-tool-pan") or nil, icon = "pan_tool", tooltip = "Pan (Space)",
      checked = function() return tool_sig:get() == "pan" end, on_clicked = function() tool_sig:set("pan") end },
    "separator",
    { id = id and (id .. "-tool-rect") or nil, icon = "rectangle", tooltip = "Draw Card",
      checked = function() return tool_sig:get() == "rect" end, on_clicked = function() tool_sig:set("rect") end },
    { id = id and (id .. "-tool-ellipse") or nil, icon = "circle", tooltip = "Draw Ellipse",
      checked = function() return tool_sig:get() == "ellipse" end, on_clicked = function() tool_sig:set("ellipse") end },
    { id = id and (id .. "-tool-freehand") or nil, icon = "draw", tooltip = "Freehand Sketch",
      checked = function() return tool_sig:get() == "freehand" end, on_clicked = function() tool_sig:set("freehand") end },
    "separator",
    { id = id and (id .. "-grid-cycle") or nil, icon = "grid_on", tooltip = "Cycle Grid (Dots / Lines / Crosses / Off)",
      on_clicked = function()
        local order = { dots = "lines", lines = "crosses", crosses = "none", none = "dots" }
        grid_sig:set(order[grid_sig:get()] or "dots")
      end },
    { id = id and (id .. "-minimap-toggle") or nil, icon = "map", tooltip = "Toggle Minimap",
      checked = function() return minimap_sig:get() end,
      on_clicked = function() minimap_sig:set(not minimap_sig:get()) end },
    { id = id and (id .. "-delete") or nil, icon = "delete", tooltip = "Delete Selected",
      on_clicked = function() delete_ids(view.selection()) end },
  } }

  -- Floating zoom & coordinates pill at bottom-left.
  local zoom_pill = floating_toolbar { id = id and (id .. "-zoom") or nil, pill = true, button_size = 30, padding = 4, items = {
    { icon = "remove", tooltip = "Zoom Out", on_clicked = function() view.zoom_by(1 / 1.25) end },
    { label = function() return ("%d%%"):format(math.floor((view.t.zoom or 1) * 100 + 0.5)) end, width = 76,
      tooltip = "Reset Zoom (100%)", on_clicked = function() view.set_view(0, 0, 1) end },
    { icon = "add", tooltip = "Zoom In", on_clicked = function() view.zoom_by(1.25) end },
    "separator",
    { icon = "fit_screen", tooltip = "Fit All Items", on_clicked = function() view.fit() end },
  } }

  -- Floating action button (with speed-dial) at bottom-right above/beside minimap.
  local fab = floating_button { id = id and (id .. "-fab") or nil, icon = "add", size = "normal",
    accessible_name = "Add Item", actions = {
      { label = "Add Card", icon = "rectangle", on_clicked = function() add_item("rect") end },
      { label = "Add Note", icon = "sticky_note_2", on_clicked = function() add_item("note") end },
      { label = "Add Node", icon = "circle", on_clicked = function() add_item("ellipse") end },
    } }

  local minimap = build_minimap(view)

  local overlay = require("lib.kit.composites.overlay").make
  local root = overlay { id = id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = spec.width or 720, height = spec.height or 460, child = canvas_node,
    overlays = {
      { node = toolbar, align = "top_center", margin = 12, z = 20 },
      { node = zoom_pill, align = "bottom_start", margin = 12, z = 20 },
      { node = minimap, align = "bottom_end", margin_x = 76, margin_y = 12, z = 18 },
      { node = fab, align = "bottom_end", margin = 14, z = 25 },
    } }

  local frame = ui.Rect { anchors = { fill = true }, color = "transparent", z = 30,
    radius = function() return tokens.shape("card_radius") or 12 end,
    border_width = 1, border_color = tokens.color("border") }
  ui.reparent(frame, root)

  local handle = {
    node = root, view = view, add_item = add_item, delete_ids = delete_ids,
    items = function() return items_sig:get() end,
    set_tool = function(t) tool_sig:set(t) end,
    set_grid = function(k) grid_sig:set(k) end,
    toggle_minimap = function() minimap_sig:set(not minimap_sig:get()) end,
    fit = function() view.fit() end,
  }
  require("lib.kit.props").keep(root, handle)
  return root, handle
end

return M
