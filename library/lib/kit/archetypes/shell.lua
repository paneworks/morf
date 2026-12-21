-- Application shells (the Shell archetype): AdwApplicationWindow, its
-- toolbar view and split views (the breakpoint bin, clamp and multi-layout
-- view are lib.kit.archetypes.adaptive's) -- a window's header bar, sidebar, content, inspector, bottom bar, banner
-- and toasts, arranged for the window's width and rearranged as it
-- narrows.
--
--     local node, app = shell.make("application_window", {
--       width = function() return win.width end, height = function() return win.height end,
--       header_bar = header, sidebar = list, content = page, inspector = details,
--       bottom_bar = tabs, banner = notice, toasts = stack,
--       sidebar_width = 280, inspector_width = 300, breakpoints = { 600, 900 },   -- or Adw conditions
--       on_breakpoint = function(layout) end,
--     })
--     app.toggle_sidebar()
--
-- Wide, the sidebar stands beside the content and the inspector beside it
-- on the other side; under the first breakpoint the sidebar becomes a
-- drawer over the content with a scrim (Escape or a press outside shuts
-- it; its leading edge bows as it slides) and the bottom bar takes its
-- place; under the last the inspector
-- hides. A navigation split view collapses into two pages instead -- the
-- sidebar, then the content over it (`app.show_content()`; Escape,
-- Alt+Left or a swipe back) -- and an overlay split view's drawer may stand
-- at the end (`sidebar_position`), stay put across a collapse
-- (`pin_sidebar`) and be swiped in and out. `sidebar_width_fraction` (0.25
-- for both split views without a `sidebar_width`), `min_sidebar_width` and
-- `max_sidebar_width` size the sidebar to the window. F9 and Ctrl+B toggle
-- the sidebar, F6 and Shift+F6 move between the regions. A toolbar view's
-- bars (`header_bar` and `toolbar_top` at the top, `toolbar_bottom` at the
-- bottom) take `top_bar_style` and `bottom_bar_style` (AdwToolbarStyle:
-- "flat", its default, "raised", "raised_border"), slide away with
-- `reveal_top_bars` and `reveal_bottom_bars` false, and the content runs
-- under them with `extend_content_to_top_edge` and `_bottom_edge`. The regions are landmarks: navigation, main and
-- complementary to a screen reader. The skin draws `background` and may
-- decorate `sidebar`'s edge; the parts are the configuration's.
local ui = require("morf.ui")
local morf = require("morf")
local control = require("lib.kit.control")

local M = {}

M.centering_policies = { "loose", "strict" }

-- An ease that overshoots a hair and settles: a drawer's spring.
local SPRINGY = { spline = { 0.2, 0.9, 0.3, 1.06, 0.6, 1.03, 0.78, 1.01, 0.9, 1.0, 1, 1 } }

local function get(v) if type(v) == "function" then return v() end return v end

function M.make(widget, spec)
  spec = spec or {}
  local W, H = spec.width, spec.height
  local inspector_w = spec.inspector_width or 300
  -- A split view has its sidebar's place made empty when it is given none,
  -- so one set later shows.
  local split = widget == "navigation_split_view" or widget == "overlay_split_view"
  local header, sidebar, content = spec.header_bar, spec.sidebar, spec.content or ui.Item {}
  if split and not sidebar then sidebar = ui.Item {} end
  local inspector, bottom, banner, toasts = spec.inspector, spec.bottom_bar, spec.banner, spec.toasts
  -- A toolbar view's bars: under the header and over the bottom, always
  -- shown (the bottom bar only stands in for a folded sidebar).
  local bar_top, bar_bottom = spec.toolbar_top, spec.toolbar_bottom
  -- A toolbar view's bars stack, so more can be added (`add_top_bar`).
  local top_stack, bottom_stack
  if widget == "toolbar_view" then
    top_stack = ui.Column { gap = 0 }
    bottom_stack = ui.Column { gap = 0 }
    if bar_top then ui.reparent(bar_top, top_stack) end
    if bar_bottom then ui.reparent(bar_bottom, bottom_stack) end
    local function stacked(column)
      return function() return math.floor((column.layout_height or 0) + 0.5) end
    end
    bar_top, bar_bottom = top_stack, bottom_stack
    spec.toolbar_top_height = spec.toolbar_top_height or stacked(top_stack)
    spec.toolbar_bottom_height = spec.toolbar_bottom_height or stacked(bottom_stack)
  end
  local t, ctl
  -- The control comes first and the regions after, so their bindings read
  -- its state from the start (a binding that ran while `t` was nil would
  -- read nothing to follow) and nothing slides into place as it opens.
  local function live() return t end
  local motion = { duration = 260, easing = "out_cubic" }
  local tokens = require("lib.kit.tokens")
  local function default_header_h() return tokens.space("header_height") or 47 end
  local function header_h() return header and (get(spec.header_height) or header.layout_height or default_header_h()) or 0 end
  local function banner_h() return banner and banner.visible ~= false and (banner.layout_height or 0) or 0 end
  local function bottom_h() return (bottom and live() and t.bottom_bar) and (spec.bottom_height or bottom.layout_height or 56) or 0 end
  local function bar_top_h() return bar_top and (get(spec.toolbar_top_height) or bar_top.layout_height or default_header_h()) or 0 end
  local function bar_bottom_h() return bar_bottom and (get(spec.toolbar_bottom_height) or bar_bottom.layout_height or default_header_h()) or 0 end
  -- The bars of an edge come and go together (`reveal_top_bars`,
  -- `reveal_bottom_bars`); the content may reach under them
  -- (`extend_content_to_top_edge`, `extend_content_to_bottom_edge`).
  local function shown(edge) return not live() or t["reveal_" .. edge .. "_bars"] ~= false end
  local function extends(edge) return live() and t["extend_content_to_" .. edge .. "_edge"] == true end
  local function top_bars_h() return header_h() + bar_top_h() end
  local function top_hidden() return shown("top") and 0 or top_bars_h() end
  local function bottom_bars_h() return shown("bottom") and bar_bottom_h() or 0 end
  local function top() return top_bars_h() - top_hidden() + banner_h() end
  local function body_h() return math.max(0, (get(H) or 0) - top() - bottom_h() - bottom_bars_h()) end
  local function content_top() return extends("top") and 0 or top() end
  local function content_h()
    local below = extends("bottom") and 0 or (bottom_h() + bottom_bars_h())
    return math.max(0, (get(H) or 0) - content_top() - below)
  end
  local reveal = { y = { duration = 250, easing = "out_cubic" } }
  local function beside() return sidebar and live() and not t.collapsed and t.sidebar_open end
  local function sidebar_w() return live() and t.sidebar_width or spec.sidebar_width or 280 end
  -- A navigation split view collapses into two pages; an overlay split
  -- view's sidebar may stand at the end.
  local pages = widget == "navigation_split_view" or spec.split == "navigation"
  local position = morf.signal("kit.shell.position." .. tostring(spec), spec.sidebar_position or "start")
  local function at_end() return position:get() == "end" end
  local function paged() return pages and live() and t.collapsed end
  local function inspecting() return inspector and live() and t.inspector_shown end
  local regions = spec.regions or {}
  if not spec.regions then
    if sidebar then regions[#regions + 1] = "sidebar" end
    regions[#regions + 1] = "content"
    if inspector then regions[#regions + 1] = "inspector" end
  end
  -- (Filled once the regions are made, below.)
  local by_region = {}
  local full = {}
  for k, v in pairs(spec) do full[k] = v end
  full.widget, full.regions, full.sidebar = widget, regions, sidebar ~= nil
  full.width = nil
  full.split = pages and "navigation" or "drawer"
  -- A toolbar view's bars are flat unless it says otherwise.
  if widget == "toolbar_view" then
    full.top_bar_style = full.top_bar_style or "flat"
    full.bottom_bar_style = full.bottom_bar_style or "flat"
  end
  if (widget == "navigation_split_view" or widget == "overlay_split_view") and spec.sidebar_width == nil
    and spec.sidebar_width_fraction == nil then
    full.sidebar_width_fraction = 0.25
  end
  -- The sidebar's bounds in their AdwLengthUnit (`sidebar_width_unit`), laid out in pixels.
  local unit = full.sidebar_width_unit
  full.sidebar_width_unit = nil
  if unit and unit ~= "px" then
    local to_px = require("lib.kit.archetypes.adaptive").to_px
    for _, k in ipairs { "min_sidebar_width", "max_sidebar_width" } do
      if type(full[k]) == "number" then full[k] = to_px(full[k], unit) end
    end
  end
  local given_region = spec.on_region
  full.on_region = function(name)
    -- Focus into the region: onto it, then on to its first control.
    local node = by_region[name]
    if node then morf.focus.set(node, true) morf.focus.next() end
    if given_region then given_region(name) end
  end
  -- The Shell's own signals are not ones lib.kit.control knows, and a
  -- handler it does not know goes to the node as a property (an unknown
  -- one, for a MouseArea): given as callable tables, they reach only the
  -- signals.
  for _, name in ipairs { "on_region", "on_breakpoint", "on_collapsed", "on_sidebar_toggled", "on_show_content" } do
    local handler = full[name]
    if type(handler) == "function" then
      full[name] = setmetatable({}, { __call = function(_, ...) return handler(...) end })
    end
  end
  local props = { width = W, height = H, focus_policy = "none", clip = true }
  for _, k in ipairs { "id", "x", "y", "anchors", "visible", "z" } do props[k] = spec[k] end
  local function key(name, modifiers)
    return function() return ctl.send("key", name, modifiers or "", "", 0) end
  end
  props.shortcuts = {
    ["F9"] = key("F9"), ["ctrl+b"] = key("b", "ctrl"), ["F6"] = key("F6"), ["shift+F6"] = key("F6", "shift"),
    -- Escape shuts an open drawer or leaves the content page, and
    -- otherwise goes on; so do Alt+Left and the back key on the content.
    ["Escape"] = function() return t ~= nil and ctl.send("key", "Escape", "", "", 0).handled end,
    ["alt+Left"] = function() return t ~= nil and ctl.send("key", "Left", "alt", "", 0).handled end,
    ["back"] = function() return t ~= nil and ctl.send("key", "XF86Back", "", "", 0).handled end,
  }
  local root
  -- The skin's grounds for the regions (its `sidebar`, `inspector`,
  -- `header_bar`, ... slots) go under each region's own content, so they
  -- move with it: a drawer's ground slides with the drawer. Placed once
  -- the regions are made, and again on a theme switch.
  local holders = {}
  local function place_grounds()
    if not ctl then return end
    local slots = ctl.slots()
    for _, name in ipairs { "content", "sidebar", "inspector", "header_bar", "toolbar_top", "toolbar_bottom",
      "bottom_bar", "banner" } do
      local node, holder = slots[name], holders[name]
      if node and holder then
        if (node.z or 0) == 0 then node.z = -1 end
        ui.reparent(node, holder)
      elseif node and next(holders) then
        -- A region this window does not have: its ground draws nothing.
        node.visible = false
      end
    end
  end
  root, t, ctl = control.make("Shell", widget, full, { props = props, on_rebuild = function() place_grounds() end })
  -- The window's width, as it is laid out, is what the breakpoints read --
  -- told first as given, so the first layout is already the right one.
  -- (Against the width last sent, not `t.width`: lib.kit.control keeps
  -- that one as the node's laid-out size for skins, so it already equals
  -- the new width and the archetype would never hear of it.)
  local sent, sent_h = tonumber(get(W)), tonumber(get(H))
  if sent and sent > 0 then ctl.send("resize", sent, sent_h) end
  -- Right to left the regions swap sides: a place `x` wide `w` from the
  -- start is that far from the end.
  local function flip(x, w)
    if root.effective_direction ~= "rtl" then return x end
    return (get(W) or 0) - x - w
  end
  -- The regions, as landmarks.
  local function region(node, role, name, props)
    local holder = ui.Item(props)
    holder.accessible_role, holder.accessible_name = role, name
    holder.focus_scope = true
    ui.reparent(node, holder)
    return holder
  end
  local function main_w()
    return math.max(0, (get(W) or 0) - (beside() and sidebar_w() or 0) - (inspecting() and inspector_w or 0))
  end
  local function side_w() return paged() and (get(W) or 0) or sidebar_w() end
  -- Where each stands, from its own edge: what a slide moves between.
  local function side_rel()
    if paged() then return t.show_content and -math.floor((get(W) or 0) * 0.3) or 0 end
    local open = live() and t.sidebar_open
    if at_end() then return open and -sidebar_w() or 0 end
    return open and 0 or -sidebar_w()
  end
  local function main_rel()
    if paged() then return t.show_content and 0 or (get(W) or 0) end
    return (beside() and not at_end()) and sidebar_w() or 0
  end
  -- (The skin's `content` slot is the page's ground: placed in the main
  -- region, not over the window.)
  local function main_x() return flip(main_rel(), main_w()) end
  local function side_x()
    if at_end() and not paged() then return flip((get(W) or 0) + side_rel(), side_w()) end
    return flip(side_rel(), side_w())
  end
  local main = region(content, "main", spec.content_name or "Content", {
    x = main_x, y = content_top, z = function() return paged() and 21 or 0 end,
    width = main_w, height = content_h, clip = true })
  local parts = { main }
  local side, scrim
  if sidebar then
    -- Collapsed, the sidebar slides over the content from its edge.
    local side_inner = ui.Item { anchors = { fill = true }, clip = true, sidebar }
    side = region(side_inner, "navigation", spec.sidebar_name or "Sidebar", {
      y = top, width = side_w, height = body_h, z = 20,
      x = side_x })
    holders.sidebar = side
    -- A ground under it, so as a drawer it covers the page it slides over:
    -- the configuration's colour, else the kit's sidebar tone.
    local ground = spec.sidebar_color or require("lib.kit.tokens").color("sidebar_bg")
    ui.reparent(ui.Rect { anchors = { fill = true }, z = -1, color = ground }, side)
    local function drawer() return live() ~= nil and not pages and t.collapsed and t.sidebar_open end
    local scrim_open = drawer()
    local scrim_shade = ui.Rect { y = top, width = W, height = body_h, z = 19,
      color = require("lib.kit.tokens").role("scrim"),
      visible = scrim_open,
      opacity = function() return drawer() and 1 or 0 end,
      behavior = { opacity = { duration = 220, easing = "out_cubic" } } }
    local scrim_hide
    morf.effect("kit.shell.scrim." .. ctl.id, function()
      local open = drawer()
      if open == scrim_open then return end
      scrim_open = open
      if scrim_hide then scrim_hide:cancel() scrim_hide = nil end
      if open then
        scrim_shade.visible = true
      else
        scrim_hide = morf.time.timer(240, function()
          scrim_hide = nil
          if not drawer() then scrim_shade.visible = false end
        end, false)
      end
    end, { owner = scrim_shade })
    parts[#parts + 1] = scrim_shade
    scrim = ui.MouseArea { y = top, width = W, height = body_h, z = 19,
      visible = drawer,
      on_clicked = function() ctl.send("dismiss") end }
    parts[#parts + 1] = scrim
    parts[#parts + 1] = side
  end
  if inspector then
    holders.inspector = region(inspector, "complementary", spec.inspector_name or "Details", {
      x = function() return flip((get(W) or 0) - inspector_w, inspector_w) end, y = top, width = inspector_w,
      height = body_h,
      visible = function() return inspecting() and true or false end, clip = true })
    parts[#parts + 1] = holders.inspector
  end
  if header then
    holders.header_bar = region(header, "banner", spec.title or "Header", { width = W, height = header_h,
      y = function() return -top_hidden() end, behavior = reveal })
    parts[#parts + 1] = holders.header_bar
  end
  if bar_top then
    holders.toolbar_top = region(bar_top, "toolbar", spec.toolbar_top_name or "Toolbar",
      { y = function() return header_h() - top_hidden() end, width = W, height = bar_top_h, behavior = reveal })
    parts[#parts + 1] = holders.toolbar_top
  end
  if banner then
    holders.banner = ui.Item { y = function() return top() - banner_h() end, width = W, banner }
    parts[#parts + 1] = holders.banner
  end
  if bar_bottom then
    holders.toolbar_bottom = region(bar_bottom, "toolbar", spec.toolbar_bottom_name or "Actions", {
      y = function() return (get(H) or 0) - bottom_h() - bottom_bars_h() end, width = W, height = bar_bottom_h,
      behavior = reveal })
    parts[#parts + 1] = holders.toolbar_bottom
  end
  if bottom then
    holders.bottom_bar = region(bottom, "navigation", spec.bottom_name or "Sections", {
      y = function() return (get(H) or 0) - bottom_h() end, width = W, height = bottom_h,
      visible = function() return live() ~= nil and t.bottom_bar end })
    parts[#parts + 1] = holders.bottom_bar
  end
  if toasts then parts[#parts + 1] = ui.Item { anchors = { fill = true }, z = 40, toasts } end
  by_region.sidebar, by_region.content = side, main
  holders.content = main
  -- (Made with its parts, so their stacking -- the drawer over its scrim
  -- over the content -- is the one they were given.)
  local frame = { width = W, height = H }
  for i, part in ipairs(parts) do frame[i] = part end
  ui.reparent(ui.Item(frame), root)
  place_grounds()
  -- The regions slide as the sidebar comes and goes: each stands where it
  -- now belongs at once and is drawn from where it was (`translate_x`
  -- easing back to nothing), the drawer with a hair of overshoot. Armed
  -- once they stand where they open: a shell made while the screen is
  -- busy (inside an effect, say) can see its bindings' first values land
  -- late, and would slide in from nothing. (A behavior cannot be given
  -- after a node is made, so the motion is played.)
  local armed, last_side, last_main, held = false, nil, nil, false
  morf.time.timer(300, function() armed = true end, false)
  local function slide(node, offset, easing)
    if math.abs(offset) < 0.5 then return end
    pcall(morf.animation.play, { { node = node, property = "translate_x", from = offset, to = 0,
      duration = motion.duration + 160, easing = easing } })
  end
  -- A drawer's leading edge bows as it slides (the kit's `edge` verb).
  local function lip(node, opening)
    require("lib.kit.motion").current().edge(node, { width = sidebar_w(), height = body_h(), opening = opening,
      lead_left = at_end() ~= (root.effective_direction == "rtl"), duration = motion.duration + 160 })
  end
  -- (From the start edge, so a window resized right to left, where the
  -- regions' x follows the width, slides nothing.)
  morf.effect("kit.shell.slide." .. ctl.id, function()
    local sx, mx = side_rel(), main_rel()
    local dir = root.effective_direction == "rtl" and -1 or 1
    if armed and last_main and not held then
      if side then
        slide(side, (last_side - sx) * dir, SPRINGY)
        if t.collapsed and not pages and last_side ~= sx then lip(side, t.sidebar_open) end
      end
      slide(main, (last_main - mx) * dir, motion.easing)
    end
    last_side, last_main = sx, mx
  end, { owner = root })
  morf.effect("kit.shell.width." .. ctl.id, function()
    local w, h = root.layout_width or 0, root.layout_height or 0
    if w > 0 and (w ~= sent or h ~= sent_h) then sent, sent_h = w, h ctl.send("resize", w, h) end
  end, { owner = root })
  -- Swipes: an overlay split view's sidebar shown and hidden from its
  -- edge, a navigation split view's content page swiped back.
  local swipe = require("lib.kit.swipe")
  local function dir() return root.effective_direction == "rtl" and -1 or 1 end
  -- Ends a swipe: the change made at once, the node drawn from where the
  -- finger left it and eased home.
  local function settle(node, offset, change, duration)
    held = true
    change()
    last_side, last_main = side_rel(), main_rel()
    held = false
    node.translate_x = offset
    if math.abs(offset) >= 0.5 then
      morf.animation.play { { node = node, property = "translate_x", to = 0, duration = duration, easing = "out_cubic" } }
    end
  end
  local edge_swipe
  if side and widget == "overlay_split_view" and not pages then
    local base = 0
    local function sign() return at_end() and -1 or 1 end
    edge_swipe = swipe.track(root, { snap_points = { 0, 1 }, distance = sidebar_w, reversed = not at_end(),
      progress = function() return t.sidebar_open and 1 or 0 end,
      mirrored = function() return root.effective_direction == "rtl" end,
      enabled = function()
        if pages or not t.collapsed then return false end
        if t.sidebar_open then return spec.enable_hide_gesture ~= false end
        return spec.enable_show_gesture ~= false
      end,
      on_begin_swipe = function() base = t.sidebar_open and 1 or 0 end,
      on_update_swipe = function(p) side.translate_x = (p - base) * sidebar_w() * sign() * dir() end,
      on_end_swipe = function(_, to, duration)
        local rest = side.translate_x or 0
        settle(side, rest - (to - base) * sidebar_w() * sign() * dir(), function()
          if (to == 1) ~= (t.sidebar_open == true) then ctl.send("toggle_sidebar") end
        end, duration)
      end })
  end
  if side and pages then
    swipe.track(root, { snap_points = { 0, 1 }, progress = 1,
      distance = function() return get(W) or 400 end,
      mirrored = function() return root.effective_direction == "rtl" end,
      enabled = function() return t.collapsed and t.show_content end,
      on_update_swipe = function(p) main.translate_x = (1 - p) * (get(W) or 0) * dir() end,
      on_end_swipe = function(_, to, duration)
        local rest = main.translate_x or 0
        if to == 1 then
          settle(main, rest, function() end, duration)
        else
          settle(main, rest - (get(W) or 0) * dir(), function() ctl.send("show_content", false) end, duration)
        end
      end })
  end
  local handle = { node = root, t = t }
  function handle.toggle_sidebar() ctl.send("toggle_sidebar") end
  function handle.dismiss() ctl.send("dismiss") end
  function handle.show_content(on) ctl.send("show_content", on ~= false) end
  function handle.show_sidebar(on) ctl.configure("show_sidebar", on ~= false) end
  --- AdwToolbarView's: the bars of an edge shown or hidden, the content
  --- under them, their style, and how tall they stand.
  function handle.reveal_top_bars(on) ctl.configure("reveal_top_bars", on ~= false) end
  function handle.reveal_bottom_bars(on) ctl.configure("reveal_bottom_bars", on ~= false) end
  function handle.set_top_bar_style(style) ctl.configure("top_bar_style", style) end
  function handle.set_bottom_bar_style(style) ctl.configure("bottom_bar_style", style) end
  function handle.top_bar_height() return shown("top") and top_bars_h() or 0 end
  if top_stack then
    local shelf = ui.Item { visible = false }
    function handle.add_top_bar(bar) ui.reparent(bar, top_stack) end
    function handle.add_bottom_bar(bar) ui.reparent(bar, bottom_stack) end
    function handle.remove(bar) ui.reparent(bar, shelf) end
  end
  function handle.bottom_bar_height() return bottom_bars_h() end
  handle.get_top_bar_height, handle.get_bottom_bar_height = handle.top_bar_height, handle.bottom_bar_height
  function handle.get_show_content() return t.show_content == true end
  function handle.get_show_sidebar() return t.sidebar_open == true end
  -- Adw's settings by name, read back and set again: what the model holds
  -- told to it, the rest kept here.
  local kept = {}
  for _, k in ipairs { "sidebar_width_fraction", "min_sidebar_width", "max_sidebar_width", "pin_sidebar",
    "top_bar_style", "bottom_bar_style", "reveal_top_bars", "reveal_bottom_bars", "extend_content_to_top_edge",
    "extend_content_to_bottom_edge", "collapsed" } do
    kept[k] = full[k]
    handle["get_" .. k] = function()
      local v = t[k]
      if v == nil then v = kept[k] end
      return v
    end
    handle["set_" .. k] = function(v)
      kept[k] = v
      local px = v
      if (k == "min_sidebar_width" or k == "max_sidebar_width") and type(v) == "number" and unit and unit ~= "px" then
        px = require("lib.kit.archetypes.adaptive").to_px(v, unit)
      end
      ctl.configure(k, px)
    end
  end
  function handle.get_sidebar_width_unit() return unit or "px" end
  function handle.set_sidebar_width_unit(u)
    unit = u
    handle.set_min_sidebar_width(kept.min_sidebar_width)
    handle.set_max_sidebar_width(kept.max_sidebar_width)
  end
  function handle.get_sidebar_position() return position:get() end
  function handle.set_sidebar_position(p)
    position:set(p == "end" and "end" or "start")
    if edge_swipe then edge_swipe.set_reversed(not at_end()) end
  end
  for _, k in ipairs { "enable_hide_gesture", "enable_show_gesture" } do
    handle["get_" .. k] = function() return spec[k] ~= false end
    handle["set_" .. k] = function(on) spec[k] = on end
  end
  handle.set_show_content, handle.set_show_sidebar = handle.show_content, handle.show_sidebar
  handle.set_reveal_top_bars, handle.set_reveal_bottom_bars = handle.reveal_top_bars, handle.reveal_bottom_bars
  -- What a region holds, in place of what stands there, which is taken out.
  local held = { content = content, sidebar = spec.sidebar }
  local standing = { content = content, sidebar = sidebar }
  local places = { content = main, sidebar = side }
  for _, name in ipairs { "content", "sidebar" } do
    local place = places[name]
    handle["get_" .. name] = function() return held[name] end
    handle["set_" .. name] = function(node)
      local old = standing[name]
      held[name], standing[name] = node, node
      if not place then return end
      if old and old ~= node then require("lib.kit.props").shelve(place, old) end
      if node then ui.reparent(node, place) end
    end
  end
  require("lib.kit.props").keep(root, handle)
  --- As a navigation view, for a header bar's back button: the content
  --- page of a collapsed navigation split view pops back to the sidebar.
  handle.navigation = { t = setmetatable({}, { __index = function(_, k)
    if k == "can_pop" then return t.collapsed and t.show_content and pages end
    if k == "title" then return get(spec.content_title) or "" end
  end }) }
  function handle.navigation.back() if t.collapsed and t.show_content then ctl.send("show_content", false) return true end end
  return root, handle
end


--- AdwHeaderBar: a window's title, its own controls at the start and end,
--- and the window controls -- minimize, maximize, close -- for a window
--- that decorates itself.
---
---     local node = widgets.header_bar {
---       id = "header", width = function() return win.width end, window = win,
---       title = "Settings", subtitle = function() return page:get() end,
---       start = { toggle_button }, ["end"] = { menu_button },
---     }
---
--- A press on the bar's empty part moves the window (`start_system_move`),
--- a double press maximises or restores it. `title_widget` puts a node
--- where the title is (a view switcher). `controls = false` leaves the
--- window controls out (a dialog, a phone); `decoration_layout` places
--- them as GTK's setting does (`"close:minimize,maximize"`: before the
--- colon at the start, after it at the end; the default
--- `":minimize,maximize,close"`), and `show_start_title_buttons` and
--- `show_end_title_buttons` hide either side's. `navigation` (a
--- navigation view's handle) adds a back button shown while its page can
--- pop (`show_back_button = false` leaves it out) and titles the bar with
--- the page's title. `centering_policy` is `"loose"` (the title moves
--- aside for long ends) or `"strict"` (always centred). `show_title = false`
--- (a value or a binding) hides the title. The `flat` variant
--- leaves out its ground and rule: a Shell's skin draws them under its
--- header region.
function M.header_bar(spec)
  spec = spec or {}
  local tokens = require("lib.kit.tokens")
  local press = require("lib.kit.archetypes.press")
  local skin = require("lib.kit.skin")
  local id = spec.id or "header-bar"
  local W = spec.width or 600
  local H = spec.height or function() return tokens.space("header_height") or 47 end
  local win = spec.window
  local gap = 6
  local flat = press.has(spec, "flat")
  local app = require("lib.kit.app")
  -- The window's live state, as the skin's window slots read it.
  local live = setmetatable({}, { __index = function(_, k) return win and app.states(win)[k] end })
  local function window_slot(slot, settings)
    return skin.build("window", "Window", { slot }, live, settings or {}, nil, nil)[slot]
  end
  local function toggle_maximized() win:maximized(not win:maximized()) end
  local function control(name, icon, label, action, offered)
    local child = name ~= "back" and window_slot("title_button", { name = name }) or nil
    local node = press.make("button", { id = id .. "-" .. name, width = 32, height = 32, icon = not child and icon or nil,
      child = child, variant = name == "back" and "flat circular" or "flat circular titlebutton",
      accessible_name = label, on_clicked = action, hit = "box" })
    -- A button the compositor cannot honour is not shown.
    if offered then node.visible = function() return app.capabilities(win)[offered] ~= false end end
    return node
  end
  local nav = spec.navigation
  local CONTROLS = {
    minimize = { "minimize", "Minimize", function() win:minimized(true) end, "minimize" },
    maximize = { "crop_square", "Maximize", toggle_maximized, "maximize" },
    close = { "close", "Close", function() win:close() end },
  }
  -- Adw's settings, read and set again; a revision the title's bindings read.
  local opts = { decoration_layout = spec.decoration_layout or ":minimize,maximize,close",
    show_start_title_buttons = spec.show_start_title_buttons, show_end_title_buttons = spec.show_end_title_buttons,
    show_back_button = spec.show_back_button, show_title = spec.show_title,
    centering_policy = spec.centering_policy or "loose" }
  local revision, revisions = morf.signal("kit.header_bar." .. tostring(opts), 0), 0
  local function title_buttons(list, shown)
    local out = {}
    if not (win and spec.controls ~= false and shown ~= false) then return out end
    for name in list:gmatch("[%w_]+") do
      local c = CONTROLS[name]
      if c then out[#out + 1] = control(name, c[1], c[2], c[3], c[4]) end
    end
    return out
  end
  local start_row = ui.Row { anchors = { left = true, left_margin = gap, vertical_center = true }, gap = gap, align = "center" }
  local end_row = ui.Row { anchors = { right = true, right_margin = gap, vertical_center = true }, gap = gap, align = "center" }
  -- Each side in GTK's order: the title buttons and the back button, the
  -- given widgets, the packed ones (pack_end's from the end).
  local spec_start, spec_end, packed_start, packed_end, made = {}, {}, {}, {}, {}
  for _, node in ipairs(spec.start or {}) do spec_start[#spec_start + 1] = node end
  for _, node in ipairs(spec["end"] or {}) do spec_end[#spec_end + 1] = node end
  local function arrange()
    for _, c in ipairs(made) do ui.destroy(c, true) end
    made = {}
    local layout = opts.decoration_layout
    local before, after = layout:match("^([^:]*):?(.*)$")
    if not layout:find(":", 1, true) then before, after = "", layout end
    local function put(list, row, own)
      for _, c in ipairs(list) do
        if own then made[#made + 1] = c end
        ui.reparent(c, row)
      end
    end
    put(title_buttons(before, opts.show_start_title_buttons), start_row, true)
    if nav and opts.show_back_button ~= false then
      local back = control("back", "arrow_back", "Back", function() nav.back() end)
      back.visible = function() return nav.t.can_pop == true end
      put({ back }, start_row, true)
    end
    put(spec_start, start_row) put(packed_start, start_row)
    put(packed_end, end_row) put(spec_end, end_row)
    put(title_buttons(after, opts.show_end_title_buttons), end_row, true)
  end
  arrange()
  local text = spec.title
  if text == nil and nav then text = function() return nav.t.title or "" end end
  local title = spec.title_widget or skin.draw("window_title", { id = id .. "-title", title = text or "",
    subtitle = spec.subtitle, anchors = { vertical_center = true } })
  -- Centred: always while strict; while loose, beside an end that reaches it.
  local function width(node) return node.layout_width or 0 end
  local function title_bounds()
    revision:get()
    local w = get(W) or 0
    local lo = gap + width(start_row) + gap
    local hi = w - gap - width(end_row) - gap
    if opts.centering_policy == "strict" then
      local side = math.max(lo, w - hi)
      lo, hi = side, w - side
    end
    return lo, math.max(0, hi - lo)
  end
  local function seat(t)
    t.anchors = { vertical_center = true }
    t.visible = function() revision:get() return get(opts.show_title) ~= false end
    t.x = function()
      local w, tw = get(W) or 0, width(t)
      local lo, avail = title_bounds()
      if opts.centering_policy == "strict" then return (avail - tw) / 2 end
      return math.max(0, math.min((w - tw) / 2 - lo, math.max(0, avail - tw)))
    end
  end
  seat(title)
  local title_box = ui.Item {
    x = function() local lo = title_bounds() return lo end,
    width = function() local _, avail = title_bounds() return avail end,
    height = H, clip = true,
    visible = function() revision:get() return get(opts.show_title) ~= false end,
    title,
  }
  -- The empty part of the bar: it moves the window, a double press toggles
  -- maximised, a right press opens the compositor's window menu.
  local drag = ui.MouseArea { anchors = { fill = true }, accepted_buttons = { "left", "right" },
    on_pressed = function(x, y, _, _, button)
      if not win then return end
      if button == "right" then win:show_window_menu(x, y) else win:start_system_move() end
    end,
    on_double_clicked = function(_, _, button) if win and button ~= "right" then toggle_maximized() end end }
  local ground = not flat and window_slot("header_bar", { color = spec.color }) or ui.Item { anchors = { fill = true } }
  local node = ui.Item { id = id, x = spec.x, y = spec.y, anchors = spec.anchors, width = W, height = H,
    accessible_role = "toolbar", accessible_name = spec.accessible_name or "Header bar",
    ground, drag, start_row, title_box, end_row }
  -- A skin's own mark on the bar's ground, under its contents.
  local mark = not flat and skin.find("header_mark")
  mark = type(mark) == "function" and mark { width = W, height = H } or nil
  if mark then ui.reparent(mark, ground) end
  -- AdwHeaderBar's pack_start, pack_end and remove: start widgets after the
  -- last, end widgets before the first (GTK's order from the end).
  local shelf = ui.Item { visible = false }
  ui.reparent(shelf, node)
  local handle = { node = node }
  function handle.pack_start(child) packed_start[#packed_start + 1] = child ui.reparent(child, start_row) end
  function handle.pack_end(child) table.insert(packed_end, 1, child) arrange() end
  function handle.remove(child)
    for _, list in ipairs { packed_start, packed_end, spec_start, spec_end } do
      for i, c in ipairs(list) do if c == child then table.remove(list, i) break end end
    end
    ui.reparent(child, shelf)
  end
  function handle.get_title_widget() return spec.title_widget end
  function handle.set_title_widget(widget)
    if title then ui.reparent(title, shelf) end
    spec.title_widget, title = widget, widget
    seat(title)
    ui.reparent(title, title_box)
  end
  for _, k in ipairs { "decoration_layout", "show_start_title_buttons", "show_end_title_buttons", "show_back_button",
    "show_title", "centering_policy" } do
    handle["get_" .. k] = function() return get(opts[k]) end
    handle["set_" .. k] = function(v)
      opts[k] = v
      if k ~= "show_title" and k ~= "centering_policy" then arrange() end
      revisions = revisions + 1
      revision:set(revisions)
    end
  end
  require("lib.kit.props").keep(node, handle)
  return node, handle
end

return M
