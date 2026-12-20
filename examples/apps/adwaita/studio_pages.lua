-- Extended Adwaita Gallery pages covering menus & sheets, chips/badges/steps,
-- forms/time/code, loaders/activity timeline, charts, studio canvases
-- (whiteboard, diagram, image viewer, timeline track, pixel board), and
-- workspace docking + kanban.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local composites = require("lib.kit.composites")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

local M = {}

local function val(v) if type(v) == "function" then return v() end return v end

local function captioned(text, node, width)
  return ui.Column { gap = 10, align = "center", width = width,
    widgets.label { text = text, variant = "heading", width = width, horizontal_alignment = "center" }, node }
end

local function flow(width, list, gap)
  local f = ui.Flex { direction = "row", wrap = true, gap = gap or 12, width = width, justify = "center", align = "center" }
  for _, node in ipairs(list) do ui.reparent(node, f) end
  return f
end

local function full_page(key, title, subtitle, build_body)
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

  -- Menus, Context Menu, Slide-Over Side Sheet, Accordion & Shell Previews.
  local menus_sheets = page("menus_sheets", "menu_open", "Menus & Sheets",
    "Desktop menu bars, right-click context menus, side sheets, accordions, and shell HUDs", function(w)
    local status_sig = morf.signal("gallery.menus.status", "Try the Menu Bar, right-click the card, or open the Side Sheet")

    local bar = widgets.menu_bar { id = "gallery-menu-bar", width = w, menus = {
      { label = "File", items = {
        { label = "New Project", icon = "create_new_folder", on_clicked = function() status_sig:set("File → New Project") end },
        { label = "Open Recent", icon = "history", on_clicked = function() status_sig:set("File → Open Recent") end },
        { label = "Export PNG", icon = "download", on_clicked = function() status_sig:set("File → Export PNG") end },
      } },
      { label = "Edit", items = {
        { label = "Undo", icon = "undo", on_clicked = function() status_sig:set("Edit → Undo") end },
        { label = "Redo", icon = "redo", on_clicked = function() status_sig:set("Edit → Redo") end },
        { label = "Format Document", icon = "auto_fix_high", on_clicked = function() status_sig:set("Edit → Format") end },
      } },
      { label = "View", items = {
        { label = "Show Grid", checked = true, on_toggled = function(on) status_sig:set("Grid: " .. (on and "On" or "Off")) end },
        { label = "Show Minimap", checked = true, on_toggled = function(on) status_sig:set("Minimap: " .. (on and "On" or "Off")) end },
      } },
      { label = "Help", items = {
        { label = "Keyboard Shortcuts", icon = "keyboard", on_clicked = function() status_sig:set("Help → Shortcuts") end },
        { label = "Documentation", icon = "menu_book", on_clicked = function() status_sig:set("Help → Docs") end },
      } },
    } }

    local ctx_card = ui.Rect { anchors = { fill = true },
      radius = function() return tokens.shape("card_radius") or 12 end,
      color = tokens.color("card_bg"), border_width = 1, border_color = tokens.color("border"),
      ui.Column { anchors = { center_in = true }, gap = 4, align = "center",
        widgets.image { icon = "mouse", pixel_size = 22, color = tokens.color("accent") },
        widgets.label { text = "Right-click anywhere inside this card", variant = "heading" },
        widgets.label { text = function() return status_sig:get() end, variant = "caption dim" } } }

    local ctx_zone, ctx_h = widgets.context_menu { id = "gallery-context-zone", width = w, height = 104,
      child = ctx_card, items = {
        { label = "Inspect Element", icon = "code", on_clicked = function() status_sig:set("Context → Inspect") end },
        { label = "Duplicate Node", icon = "content_copy", on_clicked = function() status_sig:set("Context → Duplicate") end },
        { label = "Pin to Workspace", checked = false, on_toggled = function(on) status_sig:set("Pinned: " .. tostring(on)) end },
        { label = "Delete", icon = "delete", on_clicked = function() status_sig:set("Context → Delete") end },
      } }

    local sheet_handle
    local function open_sheet()
      if not sheet_handle then
        _, sheet_handle = widgets.side_sheet { id = "gallery-side-sheet", root = get_root(),
          title = "Inspector Drawer", side = "right", width = 340,
          content = function(close)
            return ui.Column { x = 16, y = 16, gap = 14, width = 308,
              widgets.info_bar { width = 308, tone = "info", title = "Live Properties",
                description = "Slide-over drawer companion to BottomSheet." },
              widgets.preferences_group { width = 308, title = "Surface Settings", rows = {
                { kind = "switch_row", title = "Snap to Grid", active = true },
                { kind = "switch_row", title = "Show Guides", active = false },
                { kind = "spin_row", title = "Grid Size", value = 24, from = 8, to = 64, step = 4 },
              } },
              widgets.button { id = "gallery-side-sheet-done", label = "Done", variant = "suggested pill",
                width = 308, on_clicked = close } }
          end }
      end
      sheet_handle.open()
    end

    local osd_val = morf.signal("gallery.osd.val", 0.68)
    local osd_handle
    local function trigger_osd()
      if not osd_handle then
        _, osd_handle = composites.osd { id = "gallery-shell-osd", root = get_root(),
          icon = "volume_up", value = function() return osd_val:get() end, timeout = 1800 }
      end
      osd_val:set(((osd_val:get() * 10 + 1) % 10 + 1) / 10)
      osd_handle.show()
    end

    local sheet_btns = flow(w, {
      widgets.button { id = "gallery-open-side-sheet", label = "Open Side Sheet", icon = "dock_to_left",
        variant = "suggested pill", on_clicked = open_sheet },
      widgets.button { id = "gallery-open-ctx-btn", label = "Trigger Context Menu", icon = "more_vert",
        on_clicked = function() ctx_h.open_at(160, 48) end },
      widgets.button { id = "gallery-trigger-osd", label = "Show Volume OSD", icon = "volume_up",
        on_clicked = trigger_osd },
    }, 10)

    local acc = widgets.accordion { id = "gallery-accordion", width = w, expanded = 1, items = {
      { title = "Adaptive Skin Tokens", icon = "palette", content = function()
        return widgets.label { text = "Every composite reads semantic palette, shape, and typography tokens directly from the active skin.",
          variant = "dim", wrap = true, width = function() return math.max(120, val(w) - 32) end }
      end },
      { title = "Keyboard & Focus Routing", icon = "keyboard", content = function()
        return widgets.label { text = "Overlays trap Tab focus, dismiss on Escape, and restore focus to the opener automatically.",
          variant = "dim", wrap = true, width = function() return math.max(120, val(w) - 32) end }
      end },
      { title = "Hardware-Accelerated Vector Rendering", icon = "bolt", content = function()
        return widgets.label { text = "Paths, rings, charts, and grids render cleanly at any DPI without bitmap scaling artifacts.",
          variant = "dim", wrap = true, width = function() return math.max(120, val(w) - 32) end }
      end },
    } }

    local inline_note = composites.notification { id = "gallery-inline-notif", inline = true, width = 480,
      notifications = {
        { title = "Workspace Synced", body = "All 37 gallery views and skin tokens passed verification.",
          app = "Morf Studio", time = "Just now", icon = "cloud_done" },
      } }

    return {
      captioned("Desktop Menu Bar", bar, w),
      captioned("Context Menu & Side Sheet", ui.Column { gap = 12, width = w, ctx_zone, sheet_btns }, w),
      captioned("Collapsible Accordion", acc, w),
      captioned("Desktop Shell Notification Card", inline_note, w),
    }
  end, true)

  -- Chips, Badges, Tag Input, Dual-Thumb Range Slider, Rating, Stepper & Pagination.
  local chips_badges = page("chips_badges", "label", "Chips, Badges & Steps",
    "Notification badges, filter chips, multi-tag input, dual range slider, ratings, steppers, and pagination", function(w)
    local range_lo = morf.signal("gallery.range.lo", 20)
    local range_hi = morf.signal("gallery.range.hi", 78)
    local rating_v = morf.signal("gallery.rating.val", 4)
    local step_v = morf.signal("gallery.stepper.val", 2)
    local page_v = morf.signal("gallery.pagination.val", 3)

    local badges_row = flow(w, {
      widgets.badge { count = 7, child = widgets.button { icon = "notifications", width = 42, height = 42,
        accessible_name = "Notifications" } },
      widgets.badge { count = 128, max = 99, tone = "accent",
        child = widgets.button { icon = "mail", width = 42, height = 42, accessible_name = "Messages" } },
      widgets.badge { dot = true, tone = "success", align = "bottom_end", offset = 0,
        child = widgets.avatar { text = "Ada Lovelace", size = 42, show_initials = true } },
      widgets.badge { text = "BETA", tone = "warning" },
      widgets.badge { text = "v1.9", tone = "accent" },
      widgets.badge { text = "LIVE", tone = "success" },
      widgets.badge { text = "OFFLINE", tone = "neutral" },
    }, 18)

    local chips_row = flow(w, {
      (widgets.chip { id = "gallery-chip-1", label = "Adwaita", selected = true }),
      (widgets.chip { id = "gallery-chip-2", label = "Wayland", icon = "desktop_windows", selected = true }),
      (widgets.chip { id = "gallery-chip-3", label = "GPU Vector", selected = false }),
      (widgets.chip { id = "gallery-chip-4", label = "Verified", tone = "success", selected = true }),
      (widgets.chip { id = "gallery-chip-5", label = "Draft", tone = "warning", selectable = false }),
      (widgets.chip { id = "gallery-chip-6", label = "Critical", tone = "error", selectable = false }),
    }, 8)

    local tags = widgets.tag_input { id = "gallery-tag-input", width = w,
      tags = { "libadwaita", "canvas", "floating-ui", "wayland" } }

    local dual_range = widgets.range_slider { id = "gallery-dual-range", width = w,
      from = 0, to = 100, low = 20, high = 78, step = 1,
      on_changed = function(a, b) range_lo:set(a) range_hi:set(b) end }

    local stars = widgets.rating { id = "gallery-rating", value = 4, max = 5, size = 28,
      on_changed = function(v) rating_v:set(v) end }

    local stepper = widgets.stepper { id = "gallery-stepper", width = w, current = function() return step_v:get() end,
      steps = { "Account", "Workspace", "Theme", "Launch" },
      on_changed = function(i) step_v:set(i) end }

    local pager = widgets.pagination { id = "gallery-pagination", total = 12, page = function() return page_v:get() end,
      on_changed = function(p) page_v:set(p) end }

    return {
      captioned("Badges & Status Dots", badges_row, w),
      captioned("Filter & Semantic Chips", chips_row, w),
      captioned("Multi-Tag Input", tags, w),
      captioned("Dual-Thumb Range Slider", ui.Column { gap = 4, width = w, align = "center",
        dual_range,
        widgets.label { text = function() return ("Selected window: %d%% – %d%%"):format(range_lo:get(), range_hi:get()) end,
          variant = "caption dim" } }, w),
      captioned("Star Rating", ui.Column { gap = 4, align = "center", width = w,
        stars,
        widgets.label { text = function() return ("Rating: %d / 5"):format(rating_v:get()) end, variant = "caption dim" } }, w),
      captioned("Multi-Step Wizard", stepper, w),
      captioned("Pagination", ui.Column { gap = 4, align = "center", width = w,
        pager,
        widgets.label { text = function() return ("Page %d of 12"):format(page_v:get()) end, variant = "caption dim" } }, w),
    }
  end, true)

  -- Forms, PIN Input, Time Picker, Drop Zone, Code Viewer & Editable Label.
  local forms_code = page("forms_code", "code", "Forms, Time & Code",
    "OTP/PIN input, time picker, file drop zone, monospace code viewer, and inline editable label", function(w)
    local pin_status = morf.signal("gallery.pin.status", "Enter 6-digit verification code")
    local time_status = morf.signal("gallery.time.status", "09:30")
    local sample_idx = 0
    local SAMPLES = { "theme-tokens.lua", "layout-spec.json", "canvas-export.svg", "icons-pack.png" }

    local pin = widgets.pin_input { id = "gallery-pin-input", length = 6, value = "4821",
      on_changed = function(v) pin_status:set("Code: " .. (v ~= "" and v or "(empty)")) end,
      on_completed = function(v) pin_status:set("Verified code " .. v) end }

    local picker = widgets.time_picker { id = "gallery-time-picker", hour = 9, minute = 30,
      on_changed = function(h, m) time_status:set(("%02d:%02d"):format(h, m)) end }

    local drop = widgets.drop_zone { id = "gallery-drop-zone", width = w,
      files = { "adwaita-tokens.lua", "mockup.png" },
      on_browse = function(add)
        sample_idx = (sample_idx % #SAMPLES) + 1
        add(SAMPLES[sample_idx])
      end }

    local snippet = table.concat({
      "local widgets = require('lib.kit.widgets')",
      "local board = widgets.infinite_canvas {",
      "  width = 920, height = 640,",
      "  grid = 'dots',",
      "  minimap = true,",
      "}",
      "return board",
    }, "\n")
    local code = widgets.code_view { id = "gallery-code-view", width = w, title = "workspace.lua",
      language = "Lua", code = snippet }

    local editable = widgets.editable_label { id = "gallery-editable-label", width = 320, height = 36,
      text = "Click to rename this document inline" }

    return {
      captioned("Verification PIN / OTP Input", ui.Column { gap = 6, align = "center", width = w,
        pin, widgets.label { text = function() return pin_status:get() end, variant = "caption dim" } }, w),
      captioned("Time Picker", ui.Column { gap = 6, align = "center", width = w,
        picker, widgets.label { text = function() return "Selected time: " .. time_status:get() end, variant = "caption dim" } }, w),
      captioned("File Drop Zone", drop, w),
      captioned("Code Viewer", code, w),
      captioned("Inline Editable Label", flow(w, { editable }), w),
    }
  end, true)

  -- Progress Rings, Skeleton Loaders & Vertical Activity Timeline.
  local progress_feedback = page("progress_feedback", "donut_large", "Loaders & Timeline",
    "Circular progress rings, skeleton loading placeholders, and activity timelines", function(w)
    local pct = morf.signal("gallery.ring.pct", 0.74)

    local rings = flow(w, {
      widgets.progress_ring { id = "gallery-ring-accent", size = 76, value = function() return pct:get() end, tone = "accent" },
      widgets.progress_ring { size = 76, value = 0.92, tone = "success" },
      widgets.progress_ring { size = 76, value = 0.56, tone = "warning" },
      widgets.progress_ring { size = 76, value = 0.28, tone = "error" },
      widgets.progress_ring { size = 76, value = function() return pct:get() end, label = "GPU", tone = "accent" },
    }, 18)

    local ring_slider = widgets.scale { width = w, from = 0, to = 1, value = function() return pct:get() end,
      digits = 2, on_moved = function(v) pct:set(v) end }

    local skel_row = flow(w, {
      widgets.skeleton { id = "gallery-skeleton-card", kind = "card", width = 264, height = 116 },
      ui.Rect { width = 264, height = 116,
        radius = function() return tokens.shape("card_radius") or 12 end,
        color = tokens.color("card_bg"), border_width = 1, border_color = tokens.color("border"),
        ui.Column { x = 14, y = 14, gap = 10, width = 236,
          ui.Row { gap = 10, align = "center",
            widgets.skeleton { kind = "circle", size = 32 },
            widgets.skeleton { kind = "rect", width = 140, height = 14 } },
          widgets.skeleton { kind = "text", width = 236, lines = 3 } } },
    }, 14)

    local timeline = widgets.activity_timeline { id = "gallery-activity-timeline", width = w, items = {
      { title = "Subtle Adwaita motion shipped", description = "Replaced liquid SDF morphs with calm timed transitions.",
        time = "2m ago", tone = "success" },
      { title = "Infinite & Drawing Canvases added", description = "Added minimap, grid switcher, vector brush, and speed dial FAB.",
        time = "18m ago", tone = "accent" },
      { title = "Multi-skin visual parity check", description = "Verified light, dark, and high contrast across 4 shipped skins.",
        time = "1h ago", tone = "warning" },
      { title = "Snapshot baseline captured", description = "Compared side-by-side against libadwaita 1.9.4 reference PNGs.",
        time = "3h ago" },
    } }

    return {
      captioned("Circular Progress Rings", ui.Column { gap = 12, width = w, rings, ring_slider }, w),
      captioned("Skeleton Loading Placeholders", skel_row, w),
      captioned("Activity Timeline", timeline, w),
    }
  end, true)

  -- Charts & Metric Sparklines.
  local charts_page = page("charts", "bar_chart", "Charts & Metrics",
    "Bar charts, donut breakdowns, and inline KPI sparklines", function(w)
    local function kpi(title, value, delta, vals, tone)
      return ui.Rect { width = 176, height = 94,
        radius = function() return tokens.shape("card_radius") or 12 end,
        color = tokens.color("card_bg"), border_width = 1, border_color = tokens.color("border"),
        widgets.label { x = 12, y = 10, text = title, variant = "caption dim" },
        widgets.label { x = 12, y = 26, text = value, variant = "title_4" },
        widgets.label { anchors = { right = true, right_margin = 12 }, y = 10, text = delta,
          variant = "caption", color = tokens.color(tone) },
        widgets.sparkline { x = 10, y = 50, width = 156, height = 36, values = vals, tone = tone } }
    end

    local kpis = flow(w, {
      kpi("Frame Time", "4.2 ms", "-38%", { 9.1, 8.4, 7.2, 6.8, 5.5, 4.9, 4.2 }, "success"),
      kpi("FPS", "144", "+12%", { 98, 112, 120, 128, 136, 142, 144 }, "accent"),
      kpi("Memory", "42 MB", "-9%", { 51, 49, 48, 46, 44, 43, 42 }, "warning"),
    }, 12)

    local bars = widgets.bar_chart { id = "gallery-bar-chart", width = w, height = 210, unit = " ms",
      show_values = true, data = {
        { label = "Layout", value = 18, tone = "accent" },
        { label = "Paint", value = 32, tone = "accent" },
        { label = "Glyphs", value = 14, tone = "success" },
        { label = "Paths", value = 24, tone = "warning" },
        { label = "Present", value = 9, tone = "success" },
        { label = "Input", value = 6, tone = "error" },
      } }

    local donut = widgets.donut_chart { id = "gallery-donut-chart", width = w, height = 186,
      center_value = "130+", center_label = "Widgets", data = {
        { label = "Core & Rows", value = 48, tone = "accent" },
        { label = "Canvases & Dock", value = 24, tone = "success" },
        { label = "Floating & Menus", value = 26, tone = "warning" },
        { label = "Charts & Forms", value = 22, tone = "error" },
      } }

    return {
      captioned("KPI Sparkline Cards", kpis, w),
      captioned("Vertical Bar Chart", bars, w),
      captioned("Donut Breakdown", donut, w),
    }
  end, true)

  -- Studio Canvases: Whiteboard, Diagram, Image Viewer, Timeline Track & Pixel Board.
  local studio_canvases = full_page("studio_canvases", "Studio Canvases",
    "Whiteboard sticky notes, flowchart diagrams, Loupe image viewer, multi-track timeline, and pixel art board",
    function(cw, ch)
      local tab = morf.signal("gallery.studio.tab", "whiteboard")
      local switcher = widgets.toggle_group { id = "gallery-studio-tabs", height = 34, homogeneous = false,
        toggles = {
          widgets.toggle { name = "whiteboard", label = "Whiteboard" },
          widgets.toggle { name = "diagram", label = "Diagram" },
          widgets.toggle { name = "image_viewer", label = "Image Viewer" },
          widgets.toggle { name = "timeline_track", label = "Timeline" },
          widgets.toggle { name = "drawing_board", label = "Pixel Board" },
        },
        item_id = function(i) return "gallery-studio-tab-" .. i end,
        active_name = function() return tab:get() end,
        on_active_changed = function(_, name) if name then tab:set(name) end end }

      local function body_h() return math.max(240, ch() - 48) end

      local wb_items = morf.signal("gallery.wb.items", {
        { id = "f1", kind = "frame", x = 36, y = 44, w = 480, h = 260, label = "Sprint Planning" },
        { id = "n1", kind = "note", x = 64, y = 78, w = 180, h = 120, tone = "warning", label = "Polish Adwaita subtle motion & focus rings" },
        { id = "n2", kind = "note", x = 276, y = 78, w = 190, h = 120, tone = "success", label = "Ship Infinite Canvas, FABs, and Command Palette" },
        { id = "n3", kind = "note", x = 160, y = 216, w = 190, h = 76, tone = "accent", label = "Verify across all 4 themes" },
      })
      local wb_node = widgets.whiteboard { id = "gallery-whiteboard", width = cw, height = body_h,
        items = function() return wb_items:get() end,
        on_moved = function(ids, dx, dy)
          local cur = wb_items:get()
          local set = {} for _, id in ipairs(ids) do set[id] = true end
          local out = {}
          for i, it in ipairs(cur) do
            if set[it.id] then
              local cp = {} for k, v in pairs(it) do cp[k] = v end
              cp.x, cp.y = cp.x + dx, cp.y + dy
              out[i] = cp
            else out[i] = it end
          end
          wb_items:set(out)
        end }

      local diag_items = {
        { id = "d1", x = 60, y = 120, w = 140, h = 56, shape = "ellipse", tone = "success", label = "Input Event" },
        { id = "d2", x = 260, y = 120, w = 160, h = 56, shape = "rect", tone = "accent", label = "Reactive Graph" },
        { id = "d3", x = 490, y = 60, w = 160, h = 56, shape = "rect", tone = "warning", label = "Layout Pass" },
        { id = "d4", x = 490, y = 180, w = 160, h = 56, shape = "rect", tone = "accent", label = "GPU Vector Pass" },
        { id = "l1", shape = "line", arrow = true, points = { 200, 148, 260, 148 }, width = 2, tone = "accent" },
        { id = "l2", shape = "line", arrow = true, points = { 420, 138, 490, 88 }, width = 2, tone = "warning" },
        { id = "l3", shape = "line", arrow = true, points = { 420, 158, 490, 208 }, width = 2, tone = "accent" },
      }
      local diag_node = widgets.diagram { id = "gallery-diagram", width = cw, height = body_h, items = diag_items }

      local img_content = ui.Rect { x = 0, y = 0, width = 360, height = 240,
        radius = 10, color = "#243b55",
        ui.Rect { x = 28, y = 44, width = 132, height = 132, radius = 66, color = "#3584e4" },
        ui.Rect { x = 132, y = 76, width = 190, height = 114, radius = 14, color = "#2ec27e", opacity = 0.85 },
        widgets.label { x = 28, y = 204, text = "Vector Artboard 360×240", color = "#ffffff", variant = "heading" } }
      local img_node = widgets.image_viewer { id = "gallery-image-viewer", width = cw, height = body_h,
        image_size = { 360, 240 }, view_x = -220, view_y = -110, content = img_content,
        items = { { id = "a1", x = 26, y = 42, w = 136, h = 136, label = "Hero Orb" } } }

      local tl_items = {
        { id = "c1", x = 12, y = 38, w = 180, h = 30, tone = "accent", label = "Intro Sequence" },
        { id = "c2", x = 206, y = 38, w = 260, h = 30, tone = "accent", label = "Main Walkthrough" },
        { id = "c3", x = 48, y = 82, w = 340, h = 30, tone = "success", label = "Ambient Track.flac" },
        { id = "c4", x = 160, y = 126, w = 210, h = 30, tone = "warning", label = "Voiceover Take 2" },
        { id = "c5", x = 386, y = 126, w = 150, h = 30, tone = "error", label = "Outro Sting" },
      }
      local tl_node = widgets.timeline_track { id = "gallery-timeline-track", width = cw, height = body_h,
        tracks = { "Video 1", "Audio 1", "Voiceover" }, zoom_x = 1.25, zoom_y = 1, items = tl_items }

      local pixels = {}
      local pattern = {
        "  XXXX  ",
        " XXXXXX ",
        "XX WW XX",
        "XXXXXXXX",
        "XXRRRRXX",
        " XXXXXX ",
        "  X  X  ",
        " XX  XX ",
      }
      for ry, line in ipairs(pattern) do
        for rx = 1, #line do
          local ch_p = line:sub(rx, rx)
          if ch_p ~= " " then
            local tone = ch_p == "W" and "paper" or (ch_p == "R" and "error" or "accent")
            pixels[#pixels + 1] = { id = "p_" .. rx .. "_" .. ry, x = (rx + 3) * 16, y = (ry + 1) * 16,
              w = 16, h = 16, tone = tone }
          end
        end
      end
      local px_node = widgets.drawing_board { id = "gallery-pixel-board", width = cw, height = body_h,
        board = { 0, 0, 256, 192 }, grid = 16, zoom = 2, items = pixels }

      local function wrap(key_name, node)
        return ui.Item { anchors = { fill = true }, visible = function() return tab:get() == key_name end, node }
      end

      return ui.Column { gap = 12, width = cw, height = ch,
        ui.Item { width = cw, height = 36,
          ui.Item { anchors = { center_in = true }, width = function() return switcher.layout_width or 480 end, height = 34,
            switcher } },
        ui.Rect { width = cw, height = body_h, clip = true,
          radius = function() return tokens.shape("card_radius") or 12 end,
          border_width = 1, border_color = tokens.color("border"),
          color = tokens.color("view_bg"),
          wrap("whiteboard", wb_node),
          wrap("diagram", diag_node),
          wrap("image_viewer", img_node),
          wrap("timeline_track", tl_node),
          wrap("drawing_board", px_node) } }
    end)

  -- Workspace Docking (DockArea / ShelfDock / DocumentTabs) & Kanban Board.
  local dock_kanban = full_page("dock_kanban", "Docking & Kanban",
    "Rearrangeable IDE dock splits & tabs plus an interactive multi-column Kanban workflow board",
    function(cw, ch)
      local mode = morf.signal("gallery.workspace.mode", "dock")
      local switcher = widgets.toggle_group { id = "gallery-workspace-tabs", height = 34, homogeneous = false,
        toggles = {
          widgets.toggle { name = "dock", label = "IDE Dock Area" },
          widgets.toggle { name = "shelf", label = "Shelf Dock" },
          widgets.toggle { name = "kanban", label = "Kanban Board" },
        },
        item_id = function(i) return "gallery-workspace-tab-" .. i end,
        active_name = function() return mode:get() end,
        on_active_changed = function(_, name) if name then mode:set(name) end end }

      local function body_h() return math.max(260, ch() - 48) end

      local function make_dock(kind, id_prefix)
        return widgets[kind] {
          id = id_prefix, width = cw, height = body_h,
          panels = {
            explorer = { title = "Explorer", icon = "folder", closable = false, content = function()
              return ui.Column { x = 12, y = 12, gap = 8, width = 180,
                widgets.label { text = "morf/", variant = "heading" },
                widgets.label { text = "  library/skins/adwaita", variant = "caption dim" },
                widgets.label { text = "  library/lib/kit/composites", variant = "caption dim" },
                widgets.label { text = "  examples/apps/adwaita", variant = "caption dim" } }
            end },
            editor = { title = "motion.lua", icon = "code", closable = false, content = function()
              return widgets.code_view { x = 12, y = 12, width = 380, title = "motion.lua", language = "Lua",
                code = "function M.travel(_, node, a, b)\n  return morf.animation.play {\n    { node = node, easing = 'out_cubic' }\n  }\nend" }
            end },
            preview = { title = "Preview", icon = "visibility", content = function()
              return ui.Column { anchors = { center_in = true }, gap = 8, align = "center",
                widgets.progress_ring { size = 64, value = 0.86, tone = "success" },
                widgets.label { text = "Live Hot-Reload Ready", variant = "caption dim" } }
            end },
            console = { title = "Output", icon = "terminal", content = function()
              return ui.Column { x = 12, y = 10, gap = 4,
                widgets.label { text = "[ok] 382 library Lua specs passed", variant = "monospace", color = tokens.color("success") },
                widgets.label { text = "[ok] 5 skins checked: 0 errors, 0 warnings", variant = "monospace dim" } }
            end },
          },
          layout = { orientation = "horizontal", ratios = { 0.28, 0.72 }, children = {
            { panels = { "explorer" } },
            { orientation = "vertical", ratios = { 0.68, 0.32 }, children = {
              { panels = { "editor", "preview" } },
              { panels = { "console" } } } } } },
        }
      end

      local dock_node = make_dock("dock_area", "gallery-dock-area")
      local shelf_node = make_dock("shelf_dock", "gallery-shelf-dock")

      local kanban_node = widgets.kanban { id = "gallery-kanban", width = cw, height = body_h, columns = {
        { id = "todo", title = "Backlog", tone = "neutral", cards = {
          { id = "k1", title = "Add SVG export pipeline", tag = "Canvas", tone = "accent" },
          { id = "k2", title = "Keyboard chord recorder", tag = "Input", tone = "warning" },
        } },
        { id = "doing", title = "In Progress", tone = "accent", cards = {
          { id = "k3", title = "Multi-skin gallery parity", tag = "Design", tone = "accent" },
          { id = "k4", title = "Dock drag-and-split polish", tag = "Workspace", tone = "warning" },
        } },
        { id = "done", title = "Shipped", tone = "success", cards = {
          { id = "k5", title = "Subtle Adwaita motion", tag = "Motion", tone = "success" },
          { id = "k6", title = "Floating UI & Speed Dial", tag = "Kit", tone = "success" },
          { id = "k7", title = "Infinite & Drawing Canvas", tag = "Canvas", tone = "success" },
        } },
      } }

      local function wrap(key_name, node)
        return ui.Item { anchors = { fill = true }, visible = function() return mode:get() == key_name end, node }
      end

      return ui.Column { gap = 12, width = cw, height = ch,
        ui.Item { width = cw, height = 36,
          ui.Item { anchors = { center_in = true }, width = function() return switcher.layout_width or 360 end, height = 34,
            switcher } },
        ui.Item { width = cw, height = body_h,
          wrap("dock", dock_node),
          wrap("shelf", shelf_node),
          wrap("kanban", kanban_node) } }
    end)

  return {
    { key = "menus_sheets", section = 8, title = "Menus & Sheets", icon = "menu_open", build = menus_sheets },
    { key = "chips_badges", section = 9, title = "Chips, Badges & Steps", icon = "label", build = chips_badges },
    { key = "forms_code", section = 9, title = "Forms, Time & Code", icon = "code", build = forms_code },
    { key = "progress_feedback", section = 9, title = "Loaders & Timeline", icon = "donut_large", build = progress_feedback },
    { key = "charts", section = 9, title = "Charts & Metrics", icon = "bar_chart", build = charts_page },
    { key = "studio_canvases", section = 10, title = "Studio Canvases", icon = "dashboard_customize", build = studio_canvases },
    { key = "dock_kanban", section = 10, title = "Docking & Kanban", icon = "view_kanban", build = dock_kanban },
  }
end

return M
