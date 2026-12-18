-- AdwAlertDialog, AdwBottomSheet and adw_show_about_dialog. An alert's
-- responses are morf-kit's AlertResponses (alert.rs): Return gives the
-- default response, Escape and a close the close response, a disabled one
-- cannot be chosen. A bottom sheet is the persistent kind: a sheet over its
-- content that opens and closes by a press, a swipe on its drag handle or
-- bottom bar, or Escape.
--
--     local alert = dialog.alert_dialog { id = "discard", root = surface_root,
--       heading = "Discard changes?", body = "They cannot be got back.",
--       responses = { { id = "cancel", label = "Cancel" },
--         { id = "discard", label = "Discard", appearance = "destructive" } },
--       default_response = "cancel", close_response = "cancel", extra_child = node,
--       heading_use_markup = false, body_use_markup = false, prefer_wide_layout = false,
--       on_response = function(id) end }
--     alert.choose(function(id) end) ; alert.set_response_enabled("discard", false)
--
--     local node, sheet = dialog.bottom_sheet { width = 400, height = 600, content = page,
--       sheet = details, bottom_bar = now_playing, open = false, modal = true,
--       show_drag_handle = true, can_open = true, can_close = true, full_width = true, align = 0.5,
--       on_open_changed = function(open) end }
--     sheet.open() sheet.close() sheet.is_open()
--
-- An alert is as wide as its words, 300 to 372 px (600 with
-- `prefer_wide_layout`, which also keeps its responses side by side while
-- they fit).
--
-- A sheet is as tall as its `sheet` node, at most the whole height, unless
-- `sheet_height` says; its drag handle lies over the top of it, and the
-- content under it dims by twice the shade.
--
-- Ids: an alert's `<id>-response-<rid>`; a sheet's `<id>-sheet`,
-- `<id>-handle`, `<id>-bar`, `<id>-scrim`.
local ui = require("morf.ui")
local control = require("lib.kit.control")

local M = {}
M.response_appearances = { "default", "suggested", "destructive" }
M.presentation_modes = { "auto", "floating", "bottom_sheet" }

local function listed(encoded, id) return tostring(encoded or ""):find("," .. id .. ",", 1, true) ~= nil end

function M.alert_dialog(spec)
  spec = spec or {}
  local popup = require("lib.kit.archetypes.popup")
  local id = spec.id
  local responses = {}
  for i, r in ipairs(spec.responses or {}) do
    responses[i] = { id = r.id, label = r.label, appearance = r.appearance or "default", enabled = r.enabled,
      use_underline = r.use_underline }
  end
  local responded, chooser, dialog
  local handle
  local model = control.headless("AlertResponses", { responses = responses,
    default_response = spec.default_response, close_response = spec.close_response,
    on_response = function(rid)
      responded = true
      handle.last_response = rid
      if spec.on_response then spec.on_response(rid) end
      local callback = chooser
      chooser = nil
      if callback then callback(rid) end
    end })
  local t = model.t
  handle = { t = t }
  local labels = morf.signal("kit.alert.labels." .. tostring(handle), 0)
  local relabels = 0
  local function buttons()
    local out = {}
    for i, r in ipairs(responses) do
      out[i] = { id = id and (id .. "-response-" .. r.id) or nil,
        label = function() labels:get() return r.label end,
        use_underline = r.use_underline ~= false,
        destructive = r.appearance == "destructive", suggested = r.appearance == "suggested",
        enabled = function() return not listed(t.disabled, r.id) end,
        on_clicked = function() model.send("respond", r.id) end }
    end
    return out
  end
  -- AdwAlertDialog's width: its words' natural width between 300 and 372,
  -- or 600 preferring the wide layout.
  local function natural_width()
    local plain = function(s) return tostring(s or ""):gsub("<[^>]*>", "") end
    local heading, body = plain(spec.heading or spec.title), plain(spec.body)
    local words = math.max(#heading * 10.5, #body * 7.4) + 48
    return math.floor(math.max(300, math.min(spec.prefer_wide_layout and 600 or 372, words)))
  end
  local function ensure()
    if dialog then return dialog end
    dialog = popup.make("alert_dialog", { id = id, root = spec.root, width = spec.width or natural_width(),
      title = spec.heading or spec.title, body = spec.body, extra_child = spec.extra_child, buttons = buttons(),
      title_markup = spec.heading_use_markup, body_markup = spec.body_use_markup,
      prefer_wide_layout = spec.prefer_wide_layout, focus_widget = spec.focus_widget,
      can_close = spec.can_close, presentation = spec.presentation,
      shortcuts = { Return = function()
        if not model.send("key", "Return").handled then return false end
        dialog.force_close()
        return true
      end },
      on_opened = function() responded = false if spec.on_opened then spec.on_opened() end end,
      on_closed = function(reason)
        if not responded then model.send("closed") end
        if spec.on_closed then spec.on_closed(reason) end
      end })
    handle.popup = dialog
    return dialog
  end
  function handle.open(anchor) ensure().open(anchor) end
  function handle.close() if dialog then dialog.close("closed") end end
  function handle.is_open() return dialog ~= nil and dialog.is_open() end
  --- Opens it and hands the response it gets to `callback`, once.
  function handle.choose(callback) chooser = callback handle.open() end
  -- A response added or taken away: the buttons are made again next time it opens.
  local function restock() if dialog and not dialog.is_open() then dialog = nil end end
  function handle.add_response(rid, label, appearance)
    responses[#responses + 1] = { id = rid, label = label, appearance = appearance or "default" }
    model.send("add", rid, label, appearance or "default")
    restock()
  end
  --- adw_alert_dialog_add_responses: pairs of id and label, in order.
  function handle.add_responses(...)
    local list = { ... }
    if type(list[1]) == "table" then
      for _, r in ipairs(list[1]) do handle.add_response(r.id or r[1], r.label or r[2], r.appearance) end
      return
    end
    for i = 1, #list - 1, 2 do handle.add_response(list[i], list[i + 1]) end
  end
  function handle.remove_response(rid)
    for i, r in ipairs(responses) do if r.id == rid then table.remove(responses, i) break end end
    model.send("remove", rid)
    restock()
  end
  function handle.has_response(rid) for _, r in ipairs(responses) do if r.id == rid then return true end end return false end
  function handle.get_response_label(rid) for _, r in ipairs(responses) do if r.id == rid then return r.label end end end
  function handle.set_response_label(rid, label)
    for _, r in ipairs(responses) do if r.id == rid then r.label = label end end
    relabels = relabels + 1
    labels:set(relabels)
  end
  function handle.get_response_enabled(rid) return handle.has_response(rid) and not listed(t.disabled, rid) end
  function handle.get_response_appearance(rid) for _, r in ipairs(responses) do if r.id == rid then return r.appearance end end end
  --- adw_alert_dialog_choose's result: the response it gave last.
  function handle.choose_finish() return handle.last_response end
  --- adw_alert_dialog_format_heading and _body (and their markup forms):
  --- `string.format`'s, set before it opens.
  function handle.format_heading(fmt, ...) spec.heading = fmt:format(...) dialog = nil end
  function handle.format_body(fmt, ...) spec.body = fmt:format(...) dialog = nil end
  function handle.format_heading_markup(fmt, ...) spec.heading_use_markup = true handle.format_heading(fmt, ...) end
  function handle.format_body_markup(fmt, ...) spec.body_use_markup = true handle.format_body(fmt, ...) end
  function handle.set_heading(s) spec.heading = s dialog = nil end
  function handle.set_body(s) spec.body = s dialog = nil end
  function handle.get_heading() return spec.heading or spec.title end
  function handle.get_body() return spec.body end
  for _, f in ipairs { "heading_use_markup", "body_use_markup", "prefer_wide_layout", "extra_child" } do
    handle["get_" .. f] = function() return spec[f] end
    handle["set_" .. f] = function(v) spec[f] = v dialog = nil end
  end
  function handle.get_default_response() return t.default_response end
  function handle.get_close_response() return t.close_response end
  function handle.set_default_response(rid) model.configure("default_response", rid) end
  function handle.set_close_response(rid) model.configure("close_response", rid) end
  function handle.set_response_enabled(rid, on) model.send("enable", rid, on ~= false) end
  function handle.set_response_appearance(rid, look)
    model.send("appearance", rid, look)
    for _, r in ipairs(responses) do if r.id == rid then r.appearance = look end end
  end
  function handle.respond(rid) if model.send("respond", rid).handled and dialog then dialog.force_close() end end
  return handle
end

function M.bottom_sheet(spec)
  spec = spec or {}
  local animation = require("lib.kit.animation")
  local swipe = require("lib.kit.swipe")
  local tokens = require("lib.kit.tokens")
  local style = require("lib.kit.style")
  local id = spec.id
  local function sid(suffix) return id and (id .. "-" .. suffix) or nil end
  local function get(v) if type(v) == "function" then return v() end return v end
  local function Wn() return get(spec.width) or 400 end
  local function Hn() return get(spec.height) or 600 end
  local handle = {}
  -- Its look, read and set by Adw's names; what it holds, set again too.
  spec = require("lib.kit.props").settable(spec, { "full_width", "align", "show_drag_handle" }, handle)
  local held, holds = morf.signal("kit.bottom_sheet.held." .. tostring(spec), 0), 0
  local function BAR() held:get() return spec.bottom_bar and (spec.bottom_bar_height or 56) or 0 end
  -- AdwBottomSheet's reveal_bottom_bar: the bar shown, the content above it.
  local reveal = morf.signal("kit.bottom_sheet.reveal." .. tostring(spec), spec.reveal_bottom_bar ~= false)
  local function bar_h() return reveal:get() and BAR() or 0 end
  local function handle_h() return get(spec.show_drag_handle) ~= false and 28 or 0 end
  -- The sheet as tall as what it holds (or `sheet_height`), never past the top.
  local holder
  local function SH()
    local h = Hn()
    if spec.sheet_height then return math.min(h, spec.sheet_height) end
    return math.max(1, math.min(h, (holder and holder.layout_height or math.floor(h * 0.6)) + handle_h()))
  end
  local p = morf.signal("kit.bottom_sheet." .. tostring(spec), spec.open and 1 or 0)
  local running
  local function is_open() return p:get() >= 0.5 end
  local function animate(to, velocity)
    if running then running.pause() end
    running = animation.spring { value_from = p:get(), value_to = to, initial_velocity = velocity or 0,
      spring_params = animation.spring_params(1, 1, 500),
      target = animation.callback_target(function(v) p:set(v) end) }
    running.play()
  end
  local state = { open = spec.open == true }
  local function set(open, velocity)
    if open == state.open then animate(open and 1 or 0, velocity) return end
    if open and spec.can_open == false then return end
    if not open and spec.can_close == false then
      if spec.on_close_attempt then spec.on_close_attempt() end
      animate(1, velocity)
      return
    end
    state.open = open
    animate(open and 1 or 0, velocity)
    if spec.on_open_changed then spec.on_open_changed(open) end
  end
  local function sheet_w()
    local w = Wn()
    if get(spec.full_width) ~= false then return w end
    return math.min(w, spec.sheet_width or 360)
  end
  local function sheet_radius() return tokens.shape("dialog_radius") or 15 end
  local function handle_radius() return math.min(3, tokens.shape("button_radius") or 3) end
  local fg = tokens.color("window_fg")
  local border = tokens.color("border")
  local shade_tok = tokens.color("shade")
  -- Drag handle band above the sheet content.
  local handle_node = ui.Item { id = sid("handle"), width = sheet_w, height = 28, z = 1,
    visible = function() return get(spec.show_drag_handle) ~= false end,
    ui.Rect { width = 54, height = 6, radius = handle_radius, anchors = { horizontal_center = true }, y = 11,
      color = function() return fg():alpha(style.high_contrast() and 0.8 or 0.25) end } }
  holder = ui.Item { width = sheet_w, y = handle_h, height = function()
    held:get()
    local s = spec.sheet
    if s and (s.layout_height or 0) > 0 then return s.layout_height end
    return math.max(1, (spec.sheet_height or math.floor(Hn() * 0.6)) - handle_h())
  end, spec.sheet }
  local sheet = ui.Rect { id = sid("sheet"), width = sheet_w, height = SH, z = 20, clip = true,
    x = function() return math.floor((Wn() - sheet_w()) * (tonumber(get(spec.align)) or 0.5)) end,
    y = function() return Hn() - p:get() * SH() end,
    visible = function() return p:get() > 0.001 end,
    top_left_radius = sheet_radius, top_right_radius = sheet_radius, color = tokens.color("dialog_bg"),
    border_width = function() return style.high_contrast() and 2 or 1 end, border_color = border,
    shadow_color = function() return style.high_contrast() and shade_tok():alpha(0) or shade_tok() end,
    shadow_blur = 5,
    accessible_role = "dialog", accessible_name = spec.accessible_name or "Sheet",
    holder, handle_node }
  -- The dimming: the shade at twice its strength.
  local scrim = ui.MouseArea { id = sid("scrim"), width = Wn, height = Hn, z = 19,
    visible = function() return spec.modal ~= false and p:get() > 0.001 end,
    on_clicked = function() set(false) end,
    ui.Rect { anchors = { fill = true },
      color = function()
        local shade = shade_tok()
        return shade:alpha(math.min(1, (shade.a or 0.07) * 2))
      end,
      opacity = function() return p:get() end } }
  local bar = ui.MouseArea { id = sid("bar"), width = Wn, height = BAR, y = function() return Hn() - BAR() end, z = 18,
    opacity = function() return 1 - p:get() end,
    visible = function() return BAR() > 0 and reveal:get() and p:get() < 0.999 end,
    on_clicked = function() set(true) end, spec.bottom_bar }
  local content = ui.Item { width = Wn, height = function() return Hn() - bar_h() end, spec.content }
  local root = ui.Item { id = id, x = spec.x, y = spec.y, anchors = spec.anchors, width = Wn, height = Hn, clip = true,
    shortcuts = { Escape = function() if not is_open() then return false end set(false) return true end },
    content, scrim, bar, sheet }
  local function track(node, opening)
    swipe.track(node, { snap_points = { 0, 1 }, distance = SH, orientation = "vertical", reversed = true,
      allow_mouse_drag = true, progress = function() return p:get() end,
      enabled = function() if opening then return not is_open() and spec.can_open ~= false end return is_open() end,
      on_begin_swipe = function() if running then running.pause() running = nil end end,
      on_update_swipe = function(v) p:set(v) end,
      on_end_swipe = function(velocity, to) set(to >= 0.5, velocity) end })
  end
  track(sheet, false)
  track(bar, true)
  function handle.open() set(true) end
  function handle.close() set(false) end
  handle.is_open = is_open
  function handle.get_open() return state.open end
  function handle.set_open(on) set(on == true) end
  function handle.get_reveal_bottom_bar() return reveal:get() end
  function handle.set_reveal_bottom_bar(on) reveal:set(on ~= false) end
  function handle.get_bottom_bar_height() return bar_h() end
  function handle.get_sheet_height() return SH() end
  function handle.get_can_open() return spec.can_open ~= false end
  function handle.set_can_open(on) spec.can_open = on end
  function handle.get_can_close() return spec.can_close ~= false end
  function handle.set_can_close(on) spec.can_close = on end
  function handle.get_modal() return spec.modal ~= false end
  function handle.set_modal(on) spec.modal = on end
  function handle.get_content() return spec.content end
  function handle.get_sheet() return spec.sheet end
  function handle.get_bottom_bar() return spec.bottom_bar end
  -- What it holds, in place of what it held, which is taken out.
  local function holding(key, slot)
    return function(node)
      local old = spec[key]
      spec[key] = node
      if old and old ~= node then require("lib.kit.props").shelve(slot, old) end
      if node then ui.reparent(node, slot) end
      holds = holds + 1
      held:set(holds)
    end
  end
  handle.set_content = holding("content", content)
  handle.set_sheet = holding("sheet", holder)
  handle.set_bottom_bar = holding("bottom_bar", bar)
  handle.node = root
  return root, handle
end

-- SPDX ids AdwLicense names.
local SPDX = { ["GPL-2.0-or-later"] = "gpl_2_0", ["GPL-3.0-or-later"] = "gpl_3_0", ["LGPL-2.1-or-later"] = "lgpl_2_1",
  ["LGPL-3.0-or-later"] = "lgpl_3_0", ["BSD-2-Clause"] = "bsd", MIT = "mit_x11", ["Artistic-2.0"] = "artistic",
  ["GPL-2.0-only"] = "gpl_2_0_only", ["GPL-3.0-only"] = "gpl_3_0_only", ["LGPL-2.1-only"] = "lgpl_2_1_only",
  ["LGPL-3.0-only"] = "lgpl_3_0_only", ["AGPL-3.0-or-later"] = "agpl_3_0", ["AGPL-3.0-only"] = "agpl_3_0_only",
  ["BSD-3-Clause"] = "bsd_3", ["Apache-2.0"] = "apache_2_0", ["MPL-2.0"] = "mpl_2_0", ["0BSD"] = "0bsd" }

--- An AppStream metainfo's about fields (`morf.apps.appstream`, each in
--- the best of `languages`, the locale's by default): its name,
--- developer, summary, icon (the component id), licence, links, the newest
--- release's version and the notes of `release_notes_version`'s release
--- (or the newest that has any). Nil and a message when it is no metainfo.
function M.appdata(xml, release_notes_version, languages)
  local component, err = morf.apps.appstream(tostring(xml or ""), languages)
  if not component then return nil, err end
  local out = { application_name = component.name, developer_name = component.developer_name,
    comments = component.summary, application_icon = component.id, website = component.urls.homepage,
    issue_url = component.urls.bugtracker, support_url = component.urls.help }
  local license = component.project_license
  if license then out.license_type = SPDX[license] or nil out.license = not SPDX[license] and license or nil end
  for _, release in ipairs(component.releases) do
    out.version = out.version or release.version
    local wanted = release_notes_version == nil and out.release_notes == nil or release.version == release_notes_version
    if wanted and release.description then
      out.release_notes, out.release_notes_version = release.description, release.version
    end
  end
  return out
end

--- adw_show_about_dialog_from_appdata: the fields a metainfo file at
--- `path` gives, then `fields` over them; nil and a message when the file
--- cannot be read.
function M.show_about_dialog_from_appdata(root, path, release_notes_version, fields)
  local xml, err = morf.fs.read(path)
  if not xml then return nil, err end
  local spec, bad = M.appdata(xml, release_notes_version)
  if not spec then return nil, bad end
  for k, v in pairs(fields or {}) do spec[k] = v end
  return M.show_about_dialog(root, spec)
end

--- adw_show_about_dialog: an about dialog over `root` with `fields`,
--- opened at once.
function M.show_about_dialog(root, fields)
  local spec = {}
  for k, v in pairs(fields or {}) do spec[k] = v end
  spec.root = root
  local _, about = require("lib.kit.composites").about_dialog(spec)
  about.open()
  return about
end

return M
