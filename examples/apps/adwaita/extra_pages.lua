-- Additional Adwaita Gallery pages showcasing floating buttons/overlays,
-- popovers, core GTK4 inputs/meters, pickers, data views, 2D drawing canvas,
-- infinite pan/zoom canvas, and specialized node-graph/map/chart canvases.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local composites = require("lib.kit.composites")
local popup = require("lib.kit.archetypes.popup")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

local M = {}

local function val(v) if type(v) == "function" then return v() end return v end

local function col_w(width, cap)
  return type(width) == "function"
    and function() return math.max(1, math.min(cap, width() - 24)) end
    or math.max(1, math.min(cap, width - 24))
end

local function captioned(text, node, width)
  return ui.Column { gap = 8, align = "center", width = width,
    widgets.label { text = text, variant = "heading", width = width, horizontal_alignment = "center" }, node }
end

local function flow(width, list, gap)
  local f = ui.Flex { direction = "row", wrap = true, gap = gap or 12, width = width, justify = "center", align = "center" }
  for _, node in ipairs(list) do ui.reparent(node, f) end
  return f
end

local function full_canvas_page(key, title, subtitle, build_body)
  return function(width, height)
    local HEAD = 58
    local pad = 16
    local function cw() return math.max(240, val(width) - pad * 2) end
    local function ch() return math.max(240, val(height) - HEAD - pad) end
    local body = build_body(cw, ch)
    body.x, body.y = pad, HEAD
    return ui.Item { id = "gallery-" .. key, width = width, height = height,
      ui.Column { x = pad, y = 10, gap = 2, width = cw,
        widgets.label { text = title, variant = "title_4", width = cw, elide = "right" },
        widgets.label { text = subtitle, variant = "caption dim", width = cw, elide = "right" } },
      body }
  end
end

function M.make(ctx)
  local page = ctx.page
  local get_root = ctx.get_root
  local open_palette = ctx.open_palette

  -- Floating Action Buttons, Speed Dial, Floating Toolbars, Overlays & Info Bars.
  local floating = page("floating", "add_circle", "Floating & Overlays",
    "Floating action buttons, speed dials, toolbars, and callouts", function(w)
    local last_action = morf.signal("gallery.floating.action", "Tap any floating control or Speed Dial")
    local tool = morf.signal("gallery.floating.tool", "brush")
    local preview_h = 240
    local stage_bg = ui.Rect { anchors = { fill = true },
      radius = function() return tokens.shape("card_radius") or 12 end,
      color = tokens.color("view_bg"), border_width = 1, border_color = tokens.color("border"),
      ui.Column { anchors = { center_in = true }, gap = 6, align = "center",
        widgets.label { text = "Overlay Surface", variant = "heading" },
        widgets.label { text = function() return last_action:get() end, variant = "caption dim" } } }

    local top_bar = composites.floating_toolbar { id = "gallery-floating-toolbar", pill = true, items = {
      { icon = "brush", tooltip = "Brush", checked = function() return tool:get() == "brush" end,
        on_clicked = function() tool:set("brush") last_action:set("Tool: Brush") end },
      { icon = "format_shapes", tooltip = "Shapes", checked = function() return tool:get() == "shapes" end,
        on_clicked = function() tool:set("shapes") last_action:set("Tool: Shapes") end },
      { icon = "text_fields", tooltip = "Text", checked = function() return tool:get() == "text" end,
        on_clicked = function() tool:set("text") last_action:set("Tool: Text") end },
      "separator",
      { icon = "share", tooltip = "Share", on_clicked = function() last_action:set("Shared canvas") end },
    } }

    local osd_bar = composites.floating_toolbar { id = "gallery-floating-osd", variant = "osd", pill = true,
      button_size = 30, padding = 4, items = {
      { icon = "skip_previous", tooltip = "Previous", on_clicked = function() last_action:set("Previous track") end },
      { icon = "play_arrow", tooltip = "Play", on_clicked = function() last_action:set("Playing") end },
      { icon = "skip_next", tooltip = "Next", on_clicked = function() last_action:set("Next track") end },
    } }

    local speed_dial = composites.floating_button { id = "gallery-speed-dial", icon = "add", size = "normal",
      accessible_name = "Quick Create", actions = {
        { id = "gallery-dial-doc", icon = "description", label = "New Document",
          on_clicked = function() last_action:set("Created Document") end },
        { id = "gallery-dial-note", icon = "sticky_note_2", label = "New Note",
          on_clicked = function() last_action:set("Created Note") end },
        { id = "gallery-dial-upload", icon = "upload", label = "Upload File",
          on_clicked = function() last_action:set("Upload dialog") end },
      } }

    local stage = composites.overlay { id = "gallery-overlay-stage", width = w, height = preview_h, child = stage_bg,
      overlays = {
        { node = top_bar, align = "top_center", margin = 12 },
        { node = osd_bar, align = "bottom_start", margin = 12 },
        { node = speed_dial, align = "bottom_end", margin = 14 },
      } }

    local fabs = flow(w, {
      (composites.floating_button { id = "gallery-fab-small", icon = "edit", size = "small", variant = "card",
        accessible_name = "Small FAB", on_clicked = function() last_action:set("Small surface FAB") end }),
      (composites.floating_button { id = "gallery-fab-normal", icon = "add", size = "normal", variant = "suggested",
        accessible_name = "Primary FAB", on_clicked = function() last_action:set("Primary FAB") end }),
      (composites.floating_button { id = "gallery-fab-extended", icon = "edit", label = "Compose", size = "normal",
        variant = "suggested", on_clicked = function() last_action:set("Extended Compose FAB") end }),
      (composites.floating_button { id = "gallery-fab-osd", icon = "fullscreen", size = "normal", variant = "osd",
        accessible_name = "OSD FAB", on_clicked = function() last_action:set("OSD FAB") end }),
      (composites.floating_button { id = "gallery-fab-large", icon = "bolt", size = "large", variant = "destructive",
        accessible_name = "Large FAB", on_clicked = function() last_action:set("Large destructive FAB") end }),
    }, 14)

    local callouts = ui.Column { gap = 10, width = w,
      (composites.info_bar { id = "gallery-info-bar", width = w, tone = "info", title = "Command Palette Ready",
        description = "Press Ctrl+K or click Open to jump between pages and skins.",
        button_label = "Open", on_button_clicked = function() if open_palette then open_palette() end end }),
      (composites.info_bar { width = w, tone = "success", title = "Build Verified",
        description = "All skin contrast and widget contract checks passed.", closable = true }),
      (composites.info_bar { width = w, tone = "warning", title = "Unsaved Changes",
        description = "Review edits before closing the workspace.", closable = true }),
    }

    return {
      captioned("Interactive Overlay & Speed Dial", stage, w),
      captioned("Floating Action Buttons", fabs, w),
      captioned("Contextual Callouts", callouts, w),
    }
  end, true)

  -- Popovers, Menus, Tooltips, DropDown & Breadcrumbs.
  local popovers = page("popovers", "chat_bubble", "Popovers & Paths",
    "Anchored popovers, menus, dropdowns, tooltips, and breadcrumbs", function(w)
    local path_sig = morf.signal("gallery.crumbs", {
      { id = "home", label = "Workspace", icon = "home" },
      { id = "src", label = "library", icon = "folder" },
      { id = "skins", label = "skins", icon = "folder" },
      { id = "adwaita", label = "adwaita", icon = "palette" },
    })
    local crumbs = composites.breadcrumb { id = "gallery-breadcrumbs",
      items = function() return path_sig:get() end,
      on_selected = function(i)
        local cur = path_sig:get()
        local trimmed = {}
        for k = 1, i do trimmed[k] = cur[k] end
        path_sig:set(trimmed)
      end }
    local reset_crumbs = widgets.button { label = "Reset Path", variant = "flat", height = 30,
      on_clicked = function()
        path_sig:set {
          { id = "home", label = "Workspace", icon = "home" },
          { id = "src", label = "library", icon = "folder" },
          { id = "skins", label = "skins", icon = "folder" },
          { id = "adwaita", label = "adwaita", icon = "palette" },
        }
      end }

    local tip_btn = widgets.button { label = "Hover for Tooltip", width = 160 }
    popup.tooltip(tip_btn, "Subtle libadwaita tooltip")

    local pop_btn = composites.menu_button { id = "gallery-popover-demo", label = "Open Popover", width = 172,
      menu_width = 236, popover = function()
        return ui.Item { width = 224, height = 114,
          ui.Column { x = 6, y = 6, gap = 8, width = 212,
            widgets.label { text = "Quick Inspector", variant = "heading", width = 212 },
            widgets.label { text = "Anchored with a crisp triangular beak and subtle ease-out fade.",
              variant = "caption dim", wrap = true, width = 212 },
            widgets.button { label = "Apply", variant = "suggested", width = 212 } } }
      end }

    local menu_btn = composites.menu_button { id = "gallery-menu-demo", label = "Menu", width = 120,
      items = {
        { label = "New Window", icon = "open_in_new" },
        { label = "Show Grid", kind = "check", checked = true },
        { label = "Export PNG", icon = "download" },
      } }

    local drop = composites.drop_down { id = "gallery-dropdown", width = 220,
      items = { "Adwaita (Subtle)", "Pixel (Stepped)", "Tsugumori (HUD)", "Material (Expressive)" }, selected = 1 }

    return {
      captioned("Breadcrumb Navigation", flow(w, { crumbs, reset_crumbs }, 10), w),
      captioned("Popovers, Menus & Tooltips", flow(w, { pop_btn, menu_btn, tip_btn }, 12), w),
      captioned("DropDown Selector", flow(w, { drop }), w),
    }
  end, true)

  -- Core GTK4 Controls, Sliders, Progress/Level Bars, Checkboxes & Text Fields.
  local controls = page("controls", "tune", "Inputs & Meters",
    "Sliders, progress bars, level meters, checkboxes, and text fields", function(w)
    local level = morf.signal("gallery.controls.level", 0.62)
    local busy = morf.signal("gallery.controls.busy", false)
    local chk1 = morf.signal("gallery.controls.chk1", true)
    local chk2 = morf.signal("gallery.controls.chk2", false)
    local radio = morf.signal("gallery.controls.radio", 1)

    local slider = widgets.scale { id = "gallery-scale", width = w, from = 0, to = 1, value = function() return level:get() end,
      digits = 2, icon = "volume_up",
      marks = { { value = 0, label = "0%" }, { value = 0.5, label = "50%" }, { value = 1, label = "100%" } },
      on_moved = function(v) level:set(v) end }

    local osd_slider = widgets.scale { id = "gallery-scale-osd", width = w, from = 0, to = 1, variant = "osd",
      value = function() return level:get() end, icon = "brightness_6", on_moved = function(v) level:set(v) end }

    local prog = widgets.progress_bar { id = "gallery-progress", width = w,
      fraction = function() return level:get() end,
      pulse = function() return busy:get() end,
      text = function() return busy:get() and "Working…" or ("%d%% complete"):format(math.floor(level:get() * 100 + 0.5)) end }

    local meter_cont = widgets.level_bar { width = w, value = function() return level:get() end,
      offsets = { low = 0.25, high = 0.75 } }
    local meter_disc = widgets.level_bar { width = w, min_value = 0, max_value = 8,
      value = function() return math.floor(level:get() * 8 + 0.5) end,
      mode = "discrete", offsets = { low = 0.25, high = 0.75 } }

    local checks = flow(w, {
      widgets.check_button { id = "gallery-check-1", width = 104, height = 28, label = "Checked",
        checked = function() return chk1:get() end, on_toggled = function(v) chk1:set(v) end },
      widgets.check_button { id = "gallery-check-2", width = 118, height = 28, label = "Unchecked",
        checked = function() return chk2:get() end, on_toggled = function(v) chk2:set(v) end },
      widgets.check_button { width = 132, height = 28, label = "Indeterminate", partial = true },
      widgets.check_button { width = 104, height = 28, label = "Option A", group = "gallery-ctrl-r",
        checked = function() return radio:get() == 1 end, on_toggled = function(v) if v then radio:set(1) end end },
      widgets.check_button { width = 104, height = 28, label = "Option B", group = "gallery-ctrl-r",
        checked = function() return radio:get() == 2 end, on_toggled = function(v) if v then radio:set(2) end end },
      widgets.switch { id = "gallery-ctrl-switch", width = 52, height = 30, checked = function() return busy:get() end,
        on_toggled = function(v) busy:set(v) end },
    }, 12)

    local fields = ui.Column { gap = 12, width = w,
      (widgets.entry { width = w, height = 38, label = "Display Name", text = "Adwaita Gallery" }),
      (widgets.search_entry { width = w, height = 38, placeholder = "Search widgets…" }),
      (widgets.password_entry { width = w, height = 38, label = "API Passphrase", text = "secret123" }),
      (widgets.text_view { width = w, height = 92, label = "Notes", text = "Multi-line text editor with clean focus ring." }),
      flow(w, {
        (widgets.spin_button { width = 148, height = 36, value = 42, from = 0, to = 100, step = 1 }),
        widgets.link_button { label = "GNOME HIG Reference", uri = "https://developer.gnome.org/hig/" },
      }, 14),
    }

    local exp = widgets.expander { width = w, title = "Expandable Details", expanded = true,
      content = ui.Item { width = w, height = 44,
        widgets.label { x = 14, anchors = { vertical_center = true }, variant = "dim",
          text = "Smooth subtle disclosure without liquid drips." } } }

    return {
      captioned("Scale & OSD Slider", ui.Column { gap = 20, width = w, slider, osd_slider }, w),
      captioned("Progress & Level Bars", ui.Column { gap = 12, width = w, prog, meter_cont, meter_disc,
        flow(w, { widgets.toggle_button { label = "Toggle Indeterminate Pulse",
          checked = function() return busy:get() end, on_toggled = function(v) busy:set(v) end } }) }, w),
      captioned("Checkboxes, Radios & Switch", checks, w),
      captioned("Text Fields & Spin Button", fields, w),
      captioned("Disclosure Expander", exp, w),
    }
  end, true)

  -- Pickers & Media Controls (Calendar, Color Chooser, Media Controls, File/Font/Emoji Dialogs).
  local choosers = page("choosers", "color_lens", "Pickers & Media",
    "Calendar, color picker, media player controls, and chooser dialogs", function(w)
    local playing = morf.signal("gallery.media.playing", false)
    local pos = morf.signal("gallery.media.pos", 96)
    local vol = morf.signal("gallery.media.vol", 0.72)
    local cal = composites.calendar { id = "gallery-calendar", width = 290 }
    local color = composites.color_chooser { id = "gallery-color-chooser", width = 280, color = "#3584e4" }
    local media = composites.media_controls { id = "gallery-media", width = w, length = 273,
      position = function() return pos:get() end, playing = function() return playing:get() end,
      volume = function() return vol:get() end,
      on_play_pause = function(p) playing:set(p) end,
      on_seek = function(s) pos:set(s) end,
      on_volume = function(v) vol:set(v) end }

    local font_dlg, emoji_dlg
    local function open_font()
      if not font_dlg then
        font_dlg = widgets.dialog { id = "gallery-font-dlg", root = get_root(), title = "Choose Font", width = 520, height = 420,
          content = (composites.font_chooser { width = 520, height = 370, on_accepted = function() font_dlg.close() end,
            on_cancelled = function() font_dlg.close() end }) }
      end
      font_dlg.open()
    end
    local function open_emoji()
      if not emoji_dlg then
        emoji_dlg = widgets.dialog { id = "gallery-emoji-dlg", root = get_root(), title = "Emoji", width = 360, height = 340,
          content = (composites.emoji_chooser { width = 360, height = 290, on_picked = function() emoji_dlg.close() end }) }
      end
      emoji_dlg.open()
    end

    return {
      captioned("Media Controls", media, w),
      captioned("Calendar & Color Chooser", flow(w, { cal, color }, 16), w),
      captioned("Chooser Dialogs", flow(w, {
        widgets.button { label = "Font Chooser", variant = "pill", height = 40, on_clicked = open_font },
        widgets.button { label = "Emoji Chooser", variant = "pill", height = 40, on_clicked = open_emoji },
      }, 12), w),
    }
  end, true)

  -- Data Views & Paned (ColumnView, TreeExpander, Paned).
  local data_views = page("data_views", "table_chart", "Data Views & Paned",
    "Sortable tables, collapsible trees, and resizable split panes", function(w)
    local rows = morf.list_model {
      { key = "1", name = "skin.lua", kind = "Manifest", size = "0.4 KB" },
      { key = "2", name = "tokens.lua", kind = "Palette", size = "5.8 KB" },
      { key = "3", name = "motion.lua", kind = "Transitions", size = "9.2 KB" },
      { key = "4", name = "clean.lua", kind = "Draw Overrides", size = "7.4 KB" },
      { key = "5", name = "infinite_canvas.lua", kind = "Composite", size = "10.6 KB" },
    }
    local table_view = widgets.column_view { id = "gallery-table", width = val(w), height = 220, variant = "data_table",
      rows = rows, columns = {
        { key = "name", title = "File", width = 250, sortable = true },
        { key = "kind", title = "Role", width = 210, sortable = true },
        { key = "size", title = "Size", width = 140, align = "right", sortable = true },
      } }

    local tree = widgets.tree_expander { id = "gallery-tree", width = 240, height = 190, row_height = 30, tree = {
      { key = "skins", label = "skins", icon = "folder", expanded = true, children = {
        { key = "adw", label = "adwaita", icon = "palette" },
        { key = "mat", label = "material", icon = "palette" },
        { key = "pix", label = "pixel", icon = "palette" },
        { key = "tsu", label = "tsugumori", icon = "palette" },
      } },
      { key = "composites", label = "composites", icon = "folder", children = {
        { key = "fab", label = "floating_button.lua", icon = "article" },
        { key = "inf", label = "infinite_canvas.lua", icon = "article" },
      } },
    } }

    local right_pane = ui.Rect { anchors = { fill = true }, color = tokens.color("view_bg"),
      widgets.label { anchors = { center_in = true }, text = "Drag the divider", variant = "dim" } }
    local paned = widgets.paned { id = "gallery-paned", width = val(w), height = 190, position = 240, min_first = 140,
      min_second = 140, first = tree, second = right_pane }

    return {
      captioned("ColumnView Data Table", table_view, w),
      captioned("Resizable Paned + TreeExpander", paned, w),
    }
  end, true)

  -- 2D Drawing Canvas.
  local drawing_canvas = full_canvas_page("canvas", "Drawing Canvas",
    "Freehand brush, geometric shapes, semantic color swatches, undo/redo, and floating toolbars",
    function(cw, ch)
      return (composites.drawing_canvas { id = "gallery-drawing-canvas", width = cw, height = ch })
    end)

  -- Infinite Pan & Zoom Canvas.
  local infinite_canvas = full_canvas_page("infinite_canvas", "Infinite Canvas",
    "Pan, zoom to cursor, drag & resize items, switch grids, jump via minimap, and add nodes via Speed Dial FAB",
    function(cw, ch)
      return (composites.infinite_canvas { id = "gallery-infinite-canvas", width = cw, height = ch })
    end)

  -- Specialized Canvases: Node Graph, Vector Map, and Chart Inspector.
  local node_graph = full_canvas_page("node_graph", "Node Graph, Map & Chart",
    "Interactive Bezier node graph, zoomable vector map, and live crosshair time-series chart",
    function(cw, ch)
      local mode = morf.signal("gallery.canvas.mode", "graph")
      local g_items = morf.signal("gallery.graph.items", {
        { id = "src", title = "Input", tone = "info", x = 40, y = 70, w = 150, h = 88, outputs = { "Color", "Mask" } },
        { id = "fx", title = "Blur", tone = "accent", x = 270, y = 90, w = 150, h = 88, inputs = { "In", "Radius" }, outputs = { "Out" } },
        { id = "out", title = "Display", tone = "success", x = 500, y = 100, w = 150, h = 64, inputs = { "Image" } },
      })
      local g_wires = morf.signal("gallery.graph.wires", {
        { id = "w1", from = "src.Color", to = "fx.In" },
        { id = "w2", from = "fx.Out", to = "out.Image" },
      })
      local function g_ports()
        local out = {}
        for _, n in ipairs(g_items:get()) do
          for i, lbl in ipairs(n.inputs or {}) do
            out[#out + 1] = { id = n.id .. "." .. lbl, item = n.id, kind = "in", label = lbl,
              x = n.x, y = n.y + 30 + (i - 1) * 24 + 14 }
          end
          for i, lbl in ipairs(n.outputs or {}) do
            out[#out + 1] = { id = n.id .. "." .. lbl, item = n.id, kind = "out", label = lbl,
              x = n.x + n.w, y = n.y + 30 + (i - 1) * 24 + 14 }
          end
        end
        return out
      end

      local graph_node = widgets.node_graph { id = "gallery-node-graph", anchors = { fill = true },
        visible = function() return mode:get() == "graph" end,
        items = function() return g_items:get() end, ports = g_ports, wires = function() return g_wires:get() end,
        on_moved = function(ids, dx, dy)
          local mv = {}
          for _, k in ipairs(ids) do mv[k] = true end
          local nxt = {}
          for _, n in ipairs(g_items:get()) do
            if mv[n.id] then
              local c = {}
              for k, v in pairs(n) do c[k] = v end
              c.x, c.y = n.x + dx, n.y + dy
              nxt[#nxt + 1] = c
            else nxt[#nxt + 1] = n end
          end
          g_items:set(nxt)
        end,
        on_connected = function(from, to)
          local nxt = {}
          for _, w in ipairs(g_wires:get()) do if w.to ~= to then nxt[#nxt + 1] = w end end
          nxt[#nxt + 1] = { id = from .. ">" .. to, from = from, to = to }
          g_wires:set(nxt)
        end }

      local map_items = {
        { id = "lake", layer = "water", shape = "polygon", selectable = false,
          points = { 420, 60, 560, 50, 640, 140, 590, 240, 450, 220 } },
        { id = "park", layer = "park", shape = "polygon", selectable = false,
          points = { 80, 90, 280, 70, 310, 220, 120, 250 } },
        { id = "road-1", layer = "road", shape = "line", width = 8, selectable = false,
          points = { 20, 280, 340, 260, 720, 310 } },
        { id = "road-2", layer = "road", shape = "line", width = 6, selectable = false,
          points = { 340, 20, 340, 480 } },
        { id = "route", layer = "route", shape = "line", width = 5,
          points = { 160, 160, 340, 260, 520, 180 } },
        { id = "pin-1", layer = "place", shape = "point", x = 160, y = 160, r = 7, label = "Central Park" },
        { id = "pin-2", layer = "place", shape = "point", x = 520, y = 180, r = 7, label = "Harbor" },
      }
      local map_node = widgets.map_view { id = "gallery-map-view", anchors = { fill = true },
        visible = function() return mode:get() == "map" end,
        items = map_items, zoom = 0.85, view_x = 0, view_y = 0, attribution = "Vector Atlas" }

      local series = {}
      for i = 0, 48 do
        series[#series + 1] = i * 20
        series[#series + 1] = 48 + 26 * math.sin(i * 0.35) + 12 * math.cos(i * 0.9)
      end
      local chart_node = widgets.chart_inspector { id = "gallery-chart-view", anchors = { fill = true },
        visible = function() return mode:get() == "chart" end,
        series = series, value_from = 0, value_to = 100, unit = "fps", zoom = 0.8, view_x = 0 }

      local switcher = widgets.toggle_group { id = "gallery-canvas-mode", height = 34, homogeneous = false,
        toggles = {
          widgets.toggle { name = "graph", label = "Node Graph", icon_name = "account_tree" },
          widgets.toggle { name = "map", label = "Vector Map", icon_name = "map" },
          widgets.toggle { name = "chart", label = "Chart", icon_name = "show_chart" },
        },
        active_name = function() return mode:get() end,
        on_active_changed = function(_, name) if name then mode:set(name) end end }

      local box = ui.Item { width = cw, height = ch, clip = true,
        graph_node, map_node, chart_node,
        ui.Rect { anchors = { fill = true }, color = "transparent", z = 30,
          radius = function() return tokens.shape("card_radius") or 12 end,
          border_width = 1, border_color = tokens.color("border") } }

      return (composites.overlay { width = cw, height = ch, child = box,
        overlays = { { node = switcher, align = "top_center", margin = 12, z = 25 } } })
    end)

  return {
    { key = "floating", section = 8, title = "Floating & Overlays", icon = "add_circle", build = floating },
    { key = "popovers", section = 8, title = "Popovers & Paths", icon = "chat_bubble", build = popovers },
    { key = "controls", section = 9, title = "Inputs & Meters", icon = "tune", build = controls },
    { key = "choosers", section = 9, title = "Pickers & Media", icon = "color_lens", build = choosers },
    { key = "data_views", section = 9, title = "Data Views & Paned", icon = "table_chart", build = data_views },
    { key = "canvas", section = 10, title = "Drawing Canvas", icon = "draw", build = drawing_canvas },
    { key = "infinite_canvas", section = 10, title = "Infinite Canvas", icon = "open_with", build = infinite_canvas },
    { key = "node_graph", section = 10, title = "Node Graph & Map", icon = "account_tree", build = node_graph },
  }
end

return M
