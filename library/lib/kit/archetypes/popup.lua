-- Popups (the Popup archetype) on surfaces of their own and on the
-- engine's overlay layer: popovers and their menus, tooltips, dialogs, a
-- bottom sheet, toasts -- and a shell's drawers, tracked where they
-- already are.
--
--     local menu = popup.make("popover_menu", { items = {
--       { label = "Copy", icon = "content_copy", on_clicked = copy },
--       { label = "Wrap", checked = function() return wrap:get() end, on_toggled = set_wrap },
--     } })
--     menu.open(button)            -- beside its anchor; menu.close(), menu.toggle(button)
--
--     popup.make("alert_dialog", { title = "Discard?", body = "...", width = 360, root = surface_root,
--       buttons = { { label = "Cancel" }, { label = "Discard", destructive = true, on_clicked = discard } } }).open()
--
--     popup.toast { text = "Copied", timeout = 2500, root = node }
--     popup.tooltip(target, "Mute")
--
-- A popup's own content is `spec.content` (a node), or what its widget
-- builds from `items`, `title`, `body` and `buttons`; the theme's skin
-- draws its `background` and says how it comes in (`popup_motion`).
-- `on_opened`, `on_closed(reason)` and `on_about_to_close(reason)` --
-- returning false keeps it open -- follow it. A dialog's `focus_widget`
-- takes focus once it opens, and Return activates its `default_widget` (a
-- function, or a handle's `activate`, `toggle` or `click`) when what has
-- focus does not take it; `title_markup` and `body_markup` read those as
-- markup. `popup.track(node, spec)`
-- gives a node that stays where it is (a drawer) the same behaviour:
-- Escape, a press outside, the stack.
local ui = require("morf.ui")
local control = require("lib.kit.control")
local tokens = require("lib.kit.tokens")

local M = {}
local function get(v) if type(v)=="function" then return v() end return v end
-- The scrim a modal popup lays over what is under it: the skin's scrim at
-- its dim opacity.
local function scrim()
  local color = get(tokens.role("scrim"))
  if color == nil then return true end
  return color:alpha(tokens.shape("dim_opacity") or 0.5)
end

-- Open dialogs with a default widget, the latest last.
local defaults = {}
local function forget_default(spec)
  for i = #defaults, 1, -1 do if defaults[i] == spec then table.remove(defaults, i) end end
end

--- Activates the default widget of the dialog opened last that has one
--- (an entry's `activates_default`); false when there is none.
-- The dialogs open now, oldest first: `{ handle, root }`.
local open_list = {}
local DIALOGS = { dialog = true, alert_dialog = true, about_dialog = true, preferences_dialog = true,
  shortcuts_dialog = true, bottom_sheet = true }
function M.open_dialogs() return open_list end
local function drop_dialog(h) for i, d in ipairs(open_list) do if d.handle == h then table.remove(open_list, i) break end end end

function M.activate_default()
  local spec = defaults[#defaults]
  local target = spec and get(spec.default_widget)
  if target == nil then return false end
  require("lib.kit.composites.rows").activate(target)
  return true
end

-- What each widget is unless its spec says otherwise; `dropdown`, `toast`
-- and the dialogs a composite opens are kinds of their own.
local DEFAULTS = {
  popover_menu = { placement = "bottom", close_policy = "escape+outside", padding = 6 },
  popover_menu_bar = { placement = "bottom-start", close_policy = "escape+outside", padding = 6 },
  popover = { placement = "bottom", close_policy = "escape+outside" },
  dropdown = { placement = "bottom-start", close_policy = "escape+outside" },
  tooltip = { placement = "top", close_policy = "none", focus_on_open = false },
  dialog = { placement = "center", close_policy = "escape", modal = true, dim = true, presentation = "auto" },
  alert_dialog = { placement = "center", close_policy = "escape", modal = true, dim = true },
  about_dialog = { placement = "center", close_policy = "escape", modal = true, dim = true, presentation = "auto" },
  preferences_dialog = { placement = "center", close_policy = "escape", modal = true, dim = true, presentation = "auto" },
  shortcuts_dialog = { placement = "center", close_policy = "escape", modal = true, dim = true, presentation = "auto" },
  bottom_sheet = { placement = "center", close_policy = "escape+outside", modal = true, dim = true },
  toast = { placement = "center", close_policy = "none", focus_on_open = false, padding = 12 },
}
-- Those on the dark on-screen-display ground, written in white.
local OSD = { tooltip = true, toast = true }
-- Those that open on a surface of their own beside their anchor
-- (lib.kit.archetypes.popup_surface) where there is one to be had; false
-- keeps every popup in the window's overlay layer.
local SURFACED = { popover_menu = true, popover_menu_bar = true, popover = true, dropdown = true, tooltip = true }
M.surfaces = true

-- The properties a skin's popup motion may pose, each at rest.
local POSED = { transform_origin_x = 0.5, transform_origin_y = 0.5, scale = 1, scale_x = 1, scale_y = 1,
  translate_x = 0, translate_y = 0, opacity = 1 }
-- Those that come out of the press that opened them (`spec.pour`).
local POURS = { dialog = true, alert_dialog = true, about_dialog = true, preferences_dialog = true,
  shortcuts_dialog = true }

--- The press a popup opens from (`anchor`, or one pressed in the last
--- moment) and its box from the top left of `root`; nil when there is none.
local function source_of(anchor, root)
  local press = require("lib.kit.archetypes.press").last
  local node = anchor
  if not node and press and morf.time.now_ms() - press.at < 400 then node = press.node end
  local rect = node and require("lib.kit.app").rect_in(node, root)
  if rect then return node, rect end
end

local function merged(widget, spec)
  local out = {}
  for k, v in pairs(DEFAULTS[widget] or {}) do out[k] = v end
  for k, v in pairs(spec or {}) do out[k] = v end
  out.widget = widget
  -- AdwDialog's content size: given, or the content's own when it follows.
  out.width = out.width or out.content_width
  out.height = out.height or out.content_height
  if out.follows_content_size then out.width, out.height = nil, nil end
  return out
end

--- The content a widget builds from its spec, when it is given none.
local function build_content(widget, spec, close)
  if spec.content then return spec.content end
  local kit = require("lib.kit.widgets")
  -- `width` describes the background, so its padding belongs outside the
  -- generated rows and dialog body. Keep bindings live when it resizes.
  local pad=spec.padding or 0
  local function content_width(fallback)
    return function()
      local outer=get(spec.width)
      return math.max(1,outer and outer-2*pad or get(fallback))
    end
  end
  if spec.items then
    return require("lib.kit.archetypes.popup_menu").rows(spec, close, pad, content_width(spec.item_width or 200))
  end
  -- A dialog: a title, a body and a row of buttons; an alert's centred,
  -- its responses as wide as each other.
  local alert = widget == "alert_dialog"
  local body_size = (tokens.type("body") or {}).size or 13
  local width=content_width(360)
  local function inner() return math.max(1,width()-(alert and 48 or 40)) end
  local column = { gap = alert and 10 or 12, x = alert and 24 or 20, y = alert and 32 or 18, width = inner,
    align = alert and "center" or nil }
  -- The ink that reads on its ground: the inverse ink on a tooltip's or a
  -- toast's ground, the dialog's or the popover's foreground otherwise.
  local dialog = widget:match("dialog$") ~= nil
  local ink = spec.ink or (OSD[widget] and tokens.role("ink_inverse")) or tokens.color(dialog and "dialog_fg" or "popover_fg")
  local ink_lo = spec.ink or (OSD[widget] and tokens.role("ink_inverse", 0.72))
    or tokens.color(dialog and "dialog_fg" or "popover_fg", 0.72)
  local function text(props) return kit.label(props) end
  -- Words alone (a tooltip, a toast): as wide as they are.
  if spec.text and not spec.title and not spec.body and not spec.buttons then
    return text { text = spec.text, font_size = body_size, color = ink,
      width=spec.width and width or nil,wrap=spec.width~=nil }
  end
  -- A dialog's title: shown once it has one, so it may be set later.
  if spec.title or (dialog and spec.shown_title) then
    local function title()
      local s = spec.shown_title and spec.shown_title() or spec.title
      return s ~= nil and tostring(s) or ""
    end
    column[#column + 1] = text { text = not spec.title_markup and title or nil,
      markup = spec.title_markup and title or nil,
      visible = function() return title() ~= "" end, variant = alert and "title_2" or "title_4", width = inner,
      wrap=true,color = ink, horizontal_alignment = alert and "center" or nil }
  end
  if spec.body then
    column[#column + 1] = text { text = not spec.body_markup and spec.body or nil,
      markup = spec.body_markup and spec.body or nil, font_size = not alert and body_size or nil, width = inner, wrap = true,
      color = alert and ink or ink_lo, horizontal_alignment = alert and "center" or nil }
  end
  if spec.text then
    column[#column + 1] = text { text = spec.text, font_size = body_size, color = ink_lo,width=inner,wrap=true }
  end
  if spec.extra_child then column[#column + 1] = spec.extra_child end
  if alert and spec.buttons then column[#column + 1] = ui.Item { width = 1, height = 4 } end
  local measures={width=1,height=1,clip=true}
  if spec.buttons then
    local actions={}
    local ready=morf.signal("kit.popup.actions."..tostring(actions),false)
    local caption=require("lib.kit.archetypes.press")
    local font_size=tokens.type("body").size
    for i,b in ipairs(spec.buttons) do actions[i]={spec=b} end
    local function visible(action) return get(action.spec.visible)~=false end
    local function desired(action)
      ready:get()
      local content=action.control and action.control.slots().content
      local fallback=action.measure and (action.measure.layout_width or 0)+32+(action.spec.icon and 26 or 0) or 0
      return math.max(1,get(action.spec.width) or math.max(96,caption.preferred_width(content) or fallback))
    end
    local GAP,BH=alert and 12 or 8,alert and 44 or 34
    local function height(action) return math.max(1,get(action.spec.height) or BH) end
    local function total()
      local n,w,h=0,0,0
      for _,action in ipairs(actions) do
        if visible(action) then n,w,h=n+1,w+desired(action),math.max(h,height(action)) end
      end
      return w+math.max(0,n-1)*GAP,h,n
    end
    local function share() local _,_,n=total() return n>0 and (inner()-(n-1)*GAP)/n or inner() end
    local function stacked()
      if not alert or spec.prefer_wide_layout then return total()>inner() end
      for _,action in ipairs(actions) do if visible(action) and desired(action)>share() then return true end end
      return false
    end
    local function row_height()
      local _,h,n=total()
      if not stacked() then return h end
      h=math.max(0,n-1)*GAP
      for _,action in ipairs(actions) do if visible(action) then h=h+height(action) end end
      return h
    end
    local row={width=inner,height=row_height,visible=function() local _,_,n=total() return n>0 end}
    for i, b in ipairs(spec.buttons) do
      local action=actions[i]
      local function offset()
        local n=0
        local from,to=1,i-1
        if alert and stacked() then from,to=i+1,#actions end
        for j=from,to do
          if visible(actions[j]) then
            n=n+(stacked() and height(actions[j]) or (alert and share() or desired(actions[j])))+GAP
          end
        end
        return n
      end
      local clicked = b.on_clicked
      -- A destructive choice (Discard, Reset) or the suggested one is
      -- drawn as such by the theme.
      local variant=b.destructive and "destructive" or b.suggested and "suggested" or nil
      if alert then variant=(variant=="destructive" and "destructive tinted" or variant or "").." response" end
      local node,_,ctl=control.make("Press","button",{widget="button",variant=variant,
        id = b.id or (spec.id and (spec.id .. "-button-" .. i)) or nil,
        label=b.label,use_underline=b.use_underline,icon=b.icon,enabled=b.enabled,visible=b.visible,accessible_name=b.accessible_name,
        width=function() return stacked() and inner() or (alert and share() or desired(action)) end,height=b.height or BH,
        x=function() return (stacked() and 0) or (alert and offset()) or inner()-total()+offset() end,
        y=function() return stacked() and offset() or (row_height()-height(action))/2 end,
        on_clicked = function() if clicked then clicked() end close("activated") end })
      action.control=ctl
      -- Text measurement fallback for skins without the shared caption helper.
      if not caption.preferred_width(ctl.slots().content) then
        local text_label = get(b.label)
        if b.use_underline and type(text_label) == "string" then text_label = text_label:gsub("_(.)", "%1") end
        action.measure=text {text=text_label or "",font_size=font_size,font_weight=500,opacity=0}
        measures[#measures+1]=action.measure
      end
      row[#row+1]=node
    end
    ready:set(true)
    -- End-aligned when there is room; full-width rows on narrow dialogs.
    column[#column + 1] = ui.Item(row)
  end
  -- The column's own margins count in the dialog's size.
  local body = ui.Column(column)
  return ui.Item { width = width, height = function() return (body.layout_height or 0) + (alert and 56 or 36) end,
    body,ui.Item(measures) }
end

--- A popup of `widget`. Returns `{ node, open(anchor), close(reason),
--- toggle(anchor), is_open(), t }`.
function M.make(widget, spec)
  spec = merged(widget, spec)
  -- AdwDialog's name for it.
  if spec.presentation_mode ~= nil then spec.presentation, spec.presentation_mode = spec.presentation_mode, nil end
  local handle = {}
  local points, breakpoints
  local root, t, ctl
  -- What it holds and its size, set again after it is built: a revision
  -- its bindings read.
  local content_now, host, seat, revisions = nil, nil, nil, 0
  local revision = morf.signal("kit.popup.revision." .. tostring(handle), 0)
  local function bump() revisions = revisions + 1 revision:set(revisions) end
  spec.shown_title = function() revision:get() return get(spec.title) end
  local own = { width = spec.width or spec.content_width, height = spec.height or spec.content_height }
  -- Return for its default widget, once it has one; out of the defaults
  -- when it closes.
  local returns = false
  local function with_return(given)
    returns = true
    local keys = {}
    for k, v in pairs(given or {}) do keys[k] = v end
    local own = require("lib.kit.archetype").own_keys("Popup", {
      Return = function()
        local target = get(spec.default_widget)
        if target == nil then return false end
        require("lib.kit.composites.rows").activate(target)
        return true
      end,
    })
    keys.Return = keys.Return or own.Return
    local closed = spec.on_closed
    spec.on_closed = function(...)
      forget_default(spec)
      if closed then return closed(...) end
    end
    return keys
  end
  -- Where the theme pours a dialog from: set as it opens.
  local source = morf.signal("kit.popup.source." .. tostring(handle), false)
  local opener
  if POURS[widget] and spec.root then
    spec.pour = { source = function() return source:get() end, opener = function() return opener end }
  end
  -- Whether it is showing: what the theme's open pose is claimed by.
  local shown = morf.signal("kit.popup.shown." .. tostring(handle), false)
  -- "shut", "open", or "leaving": closed, but still in the layer while
  -- the theme's exit plays (`motion.linger` ms), taking no input.
  local phase = "shut"
  local motion, leave_timer
  -- The skin in use's popup motion, `{ shut, open }`, once built; the poses
  -- each skin gave, by skin name.
  local now_motion, asked = function() return nil end, {}
  local function shut_motion() local m = now_motion() return m and m.shut or nil end
  -- Each opening's own on_close: a later one makes the earlier stale.
  local generation = 0
  local anchor_now
  -- Its own surface while `lifted`, made when first needed.
  local layer, lifted
  local function linger()
    local m = shut_motion()
    local ms = m and m.linger
    if type(ms) == "function" then ms = ms() end
    return require("lib.kit.motion").wall(tonumber(ms) or 0)
  end
  local function leave()
    phase = "leaving"
    shown:set(false)
    if leave_timer then leave_timer:cancel() end
    leave_timer = morf.time.timer(linger(), function()
      leave_timer = nil
      if phase ~= "leaving" then return end
      if lifted then layer.close() else morf.overlay.close(root) end
    end, false)
  end
  -- (Out of the layer at once -- focus goes back, what is under it takes
  -- input -- and, with an exit to play, in again as a ghost: `closed`.)
  -- A close it refuses: one it cannot take (`can_close` false, which
  -- says so with `on_close_attempt`), or one its spec turns down.
  local function refuses(reason)
    if reason ~= "activated" and reason ~= "forced" and reason ~= "gone" and t and t.can_close == false then
      ctl.send("request_close", reason)
      return true
    end
    return spec.on_about_to_close ~= nil and spec.on_about_to_close(reason) == false
  end
  local function close(reason)
    if phase ~= "open" then return end
    if refuses(reason or "closed") then return end
    drop_dialog(handle)
    if lifted then layer.close(reason == "gone" and "gone" or "closed") else morf.overlay.close(root) end
  end
  -- Built when first opened: until then it would hang from nothing.
  -- Presented as a bottom sheet: hung from the root's bottom edge, as
  -- wide as the root.
  local sheet_anchor
  local function sheet() return t ~= nil and t.presented == "bottom_sheet" and spec.root ~= nil end
  -- An AdwBottomSheet hangs from the root's bottom edge too, at its own width.
  local function footed() return sheet() or (widget == "bottom_sheet" and spec.root ~= nil) end
  local function surfaced()
    return SURFACED[widget] and M.surfaces and spec.surface ~= false and anchor_now ~= nil and not footed()
      and require("lib.kit.archetypes.popup_surface").available()
  end
  local function build()
    if root then return end
    local content = build_content(widget, spec, close)
    if spec.pour then spec.pour.content = content end
    content_now = content
    local pad = spec.padding or 0
    local function sized(axis)
      revision:get()
      local given = get(spec[axis])
      if given ~= nil then return given end
      return (content_now and content_now["layout_" .. axis] or 0) + 2 * pad
    end
    local function base_w() return sized("width") end
    local props = {
      width = function() if sheet() then return spec.root.layout_width or base_w() end return base_w() end,
      height = function() return sized("height") end,
      focus_policy = "none", shortcuts = spec.shortcuts,
    }
    -- AdwDialog's default widget: Return, when what has focus does not take it.
    if spec.default_widget ~= nil then
      props.shortcuts = with_return(spec.shortcuts)
      props.focus_policy = "click"
    end
    -- How the skin in use brings it in (`popup_motion`), asked once shut and
    -- once open: its node's pose in each, which two claims hold, and the
    -- behaviours that carry it between them. The claims aim at the poses of
    -- whichever skin is in use, so a switch changes how it comes in next.
    local skin = require("lib.kit.skin")
    local function pose_of(themed, open)
      return themed(widget, spec, { open = function() return open end,
        size = function(axis) return root and root["layout_" .. axis] or 0 end })
    end
    local function current_motion()
      if spec.behavior ~= nil then return nil end
      local name = skin.current()
      if asked[name] == nil then
        local themed = skin.find("popup_motion")
        asked[name] = type(themed) == "function" and { shut = pose_of(themed, false), open = pose_of(themed, true) }
          or false
      end
      return asked[name] or nil
    end
    now_motion = current_motion
    local first = current_motion()
    motion = first and first.shut or nil
    local poses = { open = { when = shown, set = {} }, shut = { set = {} } }
    if motion then
      local function aim(which, k)
        return function()
          local m = current_motion()
          local v = m and m[which][k]
          if type(v) == "function" then v = v() end
          if v == nil then return POSED[k] end
          return v
        end
      end
      for k in pairs(POSED) do
        if spec[k] == nil then poses.shut.set[k], poses.open.set[k] = aim("shut", k), aim("open", k) end
      end
      local behavior = {}
      for k, v in pairs(motion.behavior or {}) do behavior[k] = v end
      behavior.scale_x = behavior.scale_x or behavior.scale
      behavior.scale_y = behavior.scale_y or behavior.scale_x or behavior.scale
      props.behavior = behavior
    end
    if DIALOGS[widget] then
      local function top_r()
        if widget == "alert_dialog" then
          return tokens.shape("alert_radius") or tokens.shape("dialog_radius") or 0
        end
        local dr = tokens.shape("dialog_radius") or 0
        local wr = tokens.shape("window_radius")
        return wr and math.min(wr, dr) or dr
      end
      local function foot_r()
        return (widget == "bottom_sheet" or sheet()) and 0 or top_r()
      end
      host = ui.ClipRect { anchors = { fill = true }, color = "transparent", focus_policy = "none",
        top_left_radius = top_r, top_right_radius = top_r,
        bottom_right_radius = foot_r, bottom_left_radius = foot_r,
        content }
    end
    root, t, ctl = control.make("Popup", widget, spec, {
      children = { host or content }, props = props, state = { flipped = false },
    })
    -- The skin's own pass as it comes and goes, on whichever surface holds
    -- it (`popup_motion`'s `play(node, open)`).
    local playing = false
    morf.effect("kit.popup.play." .. tostring(handle), function()
      local open = shown:get()
      if open == playing then return end
      playing = open
      local m = current_motion()
      local play = m and m[open and "open" or "shut"].play
      if play then require("lib.kit.props").untracked(function() play(root, open) end) end
    end, { owner = root })
    -- Detect when overlay placement flips the popup to the opposite side of its anchor.
    morf.effect("kit.popup.flipped." .. tostring(handle), function()
      local open = shown:get()
      if not open then return end
      local ok_r, px, py, rx, ry, pw, ph = pcall(function()
        return root.layout_x, root.layout_y, root.x, root.y, root.layout_width or 0, root.layout_height or 0
      end)
      if not ok_r then return end
      if lifted and layer then
        local lx, ly = layer.at()
        if lx then px, py = lx, ly end
      end
      local a = anchor_now
      if not a or footed() or pw <= 0 or ph <= 0 then
        t.flipped = false
        return
      end
      local ok_a, ax, ay, aw, ah = pcall(function()
        return a.layout_x or 0, a.layout_y or 0, a.layout_width or 0, a.layout_height or 0
      end)
      if not ok_a then
        t.flipped = false
        return
      end
      local side = tostring(t.placement or "center"):match("^(%a+)")
      local pcx, pcy = (px or rx or 0) + pw / 2, (py or ry or 0) + ph / 2
      local acx, acy = ax + aw / 2, ay + ah / 2
      local flipped = false
      if side == "bottom" then flipped = pcy < acy
      elseif side == "top" then flipped = pcy > acy
      elseif side == "right" then flipped = pcx < acx
      elseif side == "left" then flipped = pcx > acx
      end
      t.flipped = flipped
    end, { owner = root })
    if motion then ui.claims(root, poses) end
    local footing = spec.root and (spec.presentation == "auto" or spec.presentation == "bottom_sheet")
    if footing then root.width = props.width end
    -- Where its content sits: centred while a sheet, inside the padding.
    seat = function(c)
      if footing then
        local own_x = c.x or 0
        c.x = function()
          if sheet() then return math.max(0, ((root.layout_width or 0) - (c.layout_width or 0)) / 2) end
          return own_x
        end
      end
      if pad > 0 then c.x, c.y = pad, pad end
    end
    seat(content)
    if spec.root and spec.presentation == "auto" then
      morf.effect("kit.popup.window." .. tostring(handle), function()
        local w, h = spec.root.layout_width or 0, spec.root.layout_height or 0
        if w > 0 and h > 0 then ctl.send("resize", w, h, 1) end
      end, { owner = root })
    end
    handle.node, handle.t = root, t
  end
  -- Into the layer: as itself, or as the ghost it leaves as.
  local function place(ghost, on_close)
    generation = generation + 1
    local mine = generation
    if footed() and not sheet_anchor then
      sheet_anchor = ui.Item { width = 1, height = 1, accessible_hidden = true,
        anchors = { bottom = true, horizontal_center = true, bottom_margin = -1 } }
      ui.reparent(sheet_anchor, spec.root)
    end
    if ghost and lifted then
      root.enabled = false
      layer.open(root, { ghost = true, on_close = function(reason) if mine == generation then on_close(reason) end end })
      return
    end
    lifted = not ghost and surfaced()
    if lifted then
      layer = layer or require("lib.kit.archetypes.popup_surface").layer()
      root.enabled = true
      lifted = layer.open(root, { anchor = anchor_now, placement = t.placement,
        gap = spec.gap or (shut_motion() or {}).gap, escape = t.escape, outside = t.outside,
        focus = t.focus_on_open, except = spec.except, grab = widget ~= "tooltip",
        on_close = function(reason) if mine == generation then on_close(reason) end end })
      if lifted then return end
    end
    local options = { anchor = footed() and sheet_anchor or anchor_now, root = spec.root,
      placement = footed() and "top" or t.placement, gap = footed() and 0 or (spec.gap or (shut_motion() or {}).gap),
      margin = footed() and 0 or nil,
      except = spec.except,
      on_close = function(reason) if mine == generation then on_close(reason) end end }
    -- (A ghost takes no input at all: a press goes through it to what is
    -- under it, as though it had gone.)
    root.enabled = not ghost
    if ghost then
      options.dim, options.modal, options.escape, options.outside, options.focus = false, false, false, false, false
      options.restore, options.shown = false, true
    else
      options.dim, options.modal, options.escape, options.outside, options.focus =
        t.dim and scrim() or false, t.modal, t.escape, t.outside, t.focus_on_open
    end
    morf.overlay.open(root, options)
  end
  local function closed(reason)
    if phase == "leaving" then
      -- The exit has played (or the content went): out of the layer.
      if reason == "closed" or reason == "gone" then phase = "shut" end
      return
    end
    if phase ~= "open" then return end
    drop_dialog(handle)
    -- Escape or a press outside, which the layer has done already: a
    -- popup that refuses opens again; one that goes leaves as a ghost
    -- while its exit plays. (A close asked for was asked already.)
    if reason ~= "closed" and refuses(reason) then
      ctl.send("close", reason)
      phase = "shut"
      handle.open(anchor_now)
      return
    end
    if spec.close_children then spec.close_children() end
    ctl.send("close", reason)
    if linger() > 0 and reason ~= "gone" then
      place(true, closed)
      leave()
    else
      phase = "shut"
      shown:set(false)
    end
  end
  function handle.open(anchor)
    build()
    if phase == "open" then return end
    if widget ~= "tooltip" then M.hide_tooltips() end
    if leave_timer then leave_timer:cancel() leave_timer = nil end
    local was = phase
    anchor_now = anchor or spec.anchor
    phase = "open"
    -- (Live before it says it opened: what opens it may focus inside.)
    root.enabled = true
    if spec.pour then
      local node, rect = source_of(anchor, spec.root)
      opener = node
      source:set(rect or false)
    end
    ctl.send("open")
    shown:set(true)
    if DIALOGS[widget] then drop_dialog(handle) open_list[#open_list + 1] = { handle = handle, root = spec.root } end
    if spec.breakpoints and #spec.breakpoints > 0 then breakpoints() end
    -- (Taken back while leaving: out of the layer as a ghost and in again
    -- as itself, in the same turn.)
    if was == "leaving" then
      if lifted then layer.drop() else morf.overlay.close(root) end
    end
    place(false, closed)
    -- AdwDialog's focus widget: focused once it is in; with none, a dialog
    -- with a default widget holds the focus itself so Return reaches it.
    if spec.default_widget ~= nil then forget_default(spec) defaults[#defaults + 1] = spec end
    if spec.focus_widget ~= nil or spec.default_widget ~= nil then
      morf.time.timer(1, function()
        if phase ~= "open" then return end
        local target = get(spec.focus_widget)
        if target then morf.focus.set(target, true)
        elseif morf.focus.get() == nil then morf.focus.set(root, false) end
      end, false)
    end
  end
  handle.close = close
  --- Closes it at once, its exit cut short.
  function handle.dismiss()
    if phase == "open" then close("gone") return end
    if phase ~= "leaving" then return end
    if leave_timer then leave_timer:cancel() leave_timer = nil end
    if lifted then layer.close() else morf.overlay.close(root) end
  end
  --- AdwDialog's present: opened over `parent`'s window (a node in it).
  function handle.present(parent)
    if parent and spec.root == nil then spec.root = parent end
    handle.open()
  end
  function handle.get_presentation_mode() return spec.presentation end
  function handle.set_presentation_mode(mode)
    spec.presentation = mode
    if ctl then ctl.configure("presentation", mode) end
  end
  -- The size given (Adw's -1 when none), else as it was laid out.
  function handle.get_content_width()
    if own.width ~= nil then return get(own.width) end
    return root and root.layout_width or -1
  end
  function handle.get_content_height()
    if own.height ~= nil then return get(own.height) end
    return root and root.layout_height or -1
  end
  function handle.get_title() return get(spec.title) end
  function handle.get_can_close() return spec.can_close ~= false end
  function handle.get_child() return spec.content or spec.child end
  --- AdwDialog's child in place of what it held, which is taken out.
  function handle.set_child(c)
    spec.content, spec.child = c, nil
    if not root then return end
    local old = content_now
    content_now = c
    local target = host or root
    if old and old ~= c then require("lib.kit.props").shelve(target, old) end
    if c then ui.reparent(c, target) seat(c) end
    bump()
  end
  local function resize()
    if spec.follows_content_size then spec.width, spec.height = nil, nil
    else spec.width, spec.height = own.width, own.height end
    bump()
  end
  function handle.set_content_width(w) own.width = w resize() end
  function handle.set_content_height(h) own.height = h resize() end
  function handle.get_follows_content_size() return spec.follows_content_size == true end
  function handle.set_follows_content_size(on) spec.follows_content_size = on == true resize() end
  function handle.set_title(s) spec.title = s bump() end
  function handle.get_focus() return get(spec.focus_widget) end
  function handle.set_focus(w)
    spec.focus_widget = w
    if phase == "open" and w then morf.focus.set(w, true) end
  end
  function handle.get_default_widget() return get(spec.default_widget) end
  function handle.set_default_widget(w)
    spec.default_widget = w
    if root and w ~= nil and not returns then
      root.shortcuts = with_return(spec.shortcuts)
      root.focus_policy = "click"
    end
    forget_default(spec)
    if phase == "open" and w ~= nil then defaults[#defaults + 1] = spec end
  end
  -- AdwDialog's breakpoints, against its own size once it is built.
  breakpoints = function()
    if points or not root then return points end
    points = require("lib.kit.archetypes.adaptive").breakpoints(root, { breakpoints = spec.breakpoints or {},
      size = function() return root.layout_width, root.layout_height end })
    return points
  end
  function handle.add_breakpoint(b)
    spec.breakpoints = spec.breakpoints or {}
    if breakpoints() then return points.add_breakpoint(b) end
    if type(b) == "string" then b = require("lib.kit.archetypes.adaptive").breakpoint(b) end
    spec.breakpoints[#spec.breakpoints + 1] = b
    return b
  end
  function handle.current_breakpoint() return breakpoints() and points.current() or nil end
  handle.get_current_breakpoint = handle.current_breakpoint
  function handle.force_close() close("forced") end
  function handle.set_can_close(on) spec.can_close = on if ctl then ctl.configure("can_close", on) end end
  function handle.presented() return t and t.presented or "floating" end
  function handle.toggle(anchor) if phase == "open" then close("closed") else handle.open(anchor) end end
  function handle.is_open() return phase == "open" end
  return handle
end

--- A node that stays where it is, given a popup's behaviour while
--- `spec.open()` says it is open: Escape and a press outside (by
--- `close_policy`) call `spec.on_close(reason)`, which shuts it.
function M.track(node, spec)
  spec = spec or {}
  local behaviour = control.headless("Popup", {
    close_policy = spec.close_policy or "escape+outside", modal = spec.modal or false,
    focus_on_open = spec.focus_on_open or false, owner = node,
  })
  local t = behaviour.t
  local tracked = false
  morf.effect("kit.popup.track." .. tostring(node), function()
    local open = spec.open()
    if open == tracked then return end
    tracked = open
    if open then
      behaviour.send("open")
      morf.overlay.track(node, { escape = t.escape, outside = t.outside, modal = t.modal, focus = t.focus_on_open,
        anchor = spec.anchor, except = spec.except,
        on_close = function(reason)
          behaviour.send("close", reason)
          tracked = false
          if reason ~= "closed" and spec.on_close then spec.on_close(reason) end
        end })
    else
      morf.overlay.close(node)
    end
  end, { owner = node })
  return behaviour
end

--- A toast: `text` (or `content`), `timeout` (ms, 3000), `root` (the
--- surface's root, or `anchor` a node on it). Opens at once; returns the
--- popup.
function M.toast(spec)
  local toast = M.make("toast", spec)
  toast.open(spec.anchor)
  morf.time.timer(spec.timeout or 3000, function() toast.close("timeout") end, false)
  return toast
end

-- The tooltips there are, each with what hides it.
local tooltips = setmetatable({}, { __mode = "k" })

--- Hides every tooltip until the pointer leaves its target: another popup
--- opening covers them, as a press on the target does.
function M.hide_tooltips()
  for _, hide in pairs(tooltips) do hide() end
end

--- A tooltip on `target`: `text` (or a spec with `text`/`content`) after the
--- pointer rests on it for `delay` ms (600), gone when it leaves, when the
--- target is pressed or another popup opens -- and not back until the
--- pointer has left. `spec.when()`, a tracked read, may hold it back.
function M.tooltip(target, text, delay)
  local spec = type(text) == "table" and text or { text = text }
  spec.padding = spec.padding or 8
  local tip = M.make("tooltip", spec)
  local waiting
  local held = morf.signal("kit.popup.tooltip.held." .. tostring(target), false)
  local function hide()
    if waiting then waiting:cancel() waiting = nil end
    held:set(true)
    tip.close("covered")
  end
  tooltips[tip] = hide
  morf.effect("kit.popup.tooltip." .. tostring(target), function()
    local has_hover, hovered = pcall(function() return target.hovered end)
    local over = (has_hover and hovered) or target.contains_pointer
    local has_press, pressed = pcall(function() return target.pressed end)
    local allowed = spec.when == nil or spec.when() == true
    if waiting then waiting:cancel() waiting = nil end
    if not over then
      held:set(false)
      tip.close("left")
    elseif has_press and pressed then
      hide()
    elseif not allowed then
      tip.close("held")
    elseif not held:get() then
      waiting = morf.time.timer(delay or 600, function() waiting = nil tip.open(target) end, false)
    end
  end, { owner = target })
  return tip
end

return M
