-- AdwEntryRow: the title over a text field, both in the row; `text`,
-- `placeholder`, `validator` (or `input_purpose`: `"number"`, `"digits"`,
-- `"email"`, `"url"`), `max_length`, `on_text_changed(text)`,
-- `on_entry_activated(text)` (Return; `on_accepted` too; with
-- `activates_default`, the open dialog's default widget after), and
-- `show_apply_button` with `on_apply(text)`: a button at its end once the
-- text differs from what was last applied, which Return presses too.
-- `prefix` and `suffix` (a node or a list, `suffix_width` px across)
-- sit at its ends. `widget` names the field ("entry"; a password entry
-- row says "password_entry"). A pencil at the end says it can be edited
-- while it is not. The handle: `node`, `input`, `t`,
-- `text()`, `length()`, `set_text(s)`, `apply()`, `grab_focus_without_selecting()`,
-- `add_prefix`, `add_suffix`, `remove`. `attributes` (Pango's names:
-- `weight`, `style`, `family`, `size`, `foreground`, `underline`) dress
-- the text; `input_hints` (GtkInputHints: `lowercase`, `uppercase_chars`,
-- `uppercase_words`, `uppercase_sentences`, `no_emoji`, ...) shape what is
-- typed; `enable_emoji_completion` offers emoji for `:name`.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local text_field = require("lib.kit.archetypes.text_field")
local props = require("lib.kit.props")

local PURPOSE = { number = "number", digits = "integer", email = "email", url = "url" }

-- Pango attributes as the text's own properties.
local ATTRIBUTES = { weight = "font_weight", style = "font_style", family = "font_family", size = "font_size",
  foreground = "color", letter_spacing = "letter_spacing", underline = "underline" }

-- GtkInputHints that change what is typed.
local function hinted(text, hints)
  if hints.lowercase then return text:lower() end
  if hints.uppercase_chars then return text:upper() end
  if hints.uppercase_words then return (text:gsub("(%f[%w]%l)", string.upper)) end
  if hints.uppercase_sentences then return (text:gsub("^(%s*%l)", string.upper):gsub("([%.!?]%s+)(%l)", function(a, b) return a .. b:upper() end)) end
  return text
end
local function strip_emoji(text)
  return (text:gsub("[\240-\244][\128-\191][\128-\191][\128-\191]", ""):gsub("\226[\152-\157][\128-\191]", ""))
end

local function list_of(v)
  if v == nil then return {} end
  if type(v) == "table" and getmetatable(v) == nil and v[1] ~= nil then return v end
  return { v }
end

local function nodes_width(list, gap)
  local total = 0
  for i, n in ipairs(list) do
    local w = n and ((type(n.width) == "number" and n.width) or n.layout_width or 0) or 0
    if w > 0 then total = total + w + (i > 1 and gap or 0) end
  end
  return total
end

local M = {}

function M.make(spec)
  spec = spec or {}
  local text_changed = props.handler(spec, "on_text_changed", "on_changed")
  local tokens = require("lib.kit.tokens")
  local W, H = spec.width or 360, spec.height or math.max(54, tokens.space("row_height") or 54)
  local password = spec.widget == "password_entry"
  local prefixes, suffixes = list_of(spec.prefix), list_of(spec.suffix)
  local pre_w = math.max(spec.prefix_width or 0, nodes_width(prefixes, 6))
  local lead = #prefixes > 0 and (pre_w > 0 and pre_w or 28) + 8 or 0
  local pencil = tokens.extra("entry_pencil") ~= false
  local suf_w = math.max(spec.suffix_width or 0, nodes_width(suffixes, 6))
  local tail = (#suffixes > 0 and (suf_w > 0 and suf_w or 34) + 6 or 0) + (spec.show_apply_button and 40 or 0)
    + (pencil and 24 or 0)
  local hints = {}
  for _, h in ipairs(list_of(spec.input_hints)) do hints[h] = true end
  -- What can be set again after it is made.
  local opts = morf.state { max_length = spec.max_length or 0, activates_default = spec.activates_default == true,
    input_purpose = spec.input_purpose or "free_form", show_apply_button = spec.show_apply_button == true,
    enable_emoji_completion = spec.enable_emoji_completion == true }
  local validator = spec.validator
  local handle, ensure_apply, emoji_ready, emoji_setup
  local field, input, t, ctl = text_field.make("entry_row", {
    id = spec.id and (spec.id .. "-entry") or nil, width = W, height = H, label = spec.title,
    inset = { 14 + lead, 22, (password and 44 or 14) + tail, 8 }, echo = password and "password" or nil,
    reveal = password or nil, text = spec.text, placeholder = spec.placeholder,
    validator = validator or PURPOSE[spec.input_purpose or ""],
    max_length = spec.max_length and function() return opts.max_length end or nil,
    show_apply_button = spec.show_apply_button, accessible_name = spec.title,
    activates_default = function() return opts.activates_default end,
    on_edited = function(text)
      local fixed = hinted(text, hints)
      if hints.no_emoji then fixed = strip_emoji(fixed) end
      if fixed ~= text and handle then handle.set_text(fixed) text = fixed end
      if handle and opts.enable_emoji_completion and (emoji_ready or tostring(text):find(":", 1, true)) then
        if not emoji_ready then emoji_setup() end
        handle.complete_emoji(text)
      end
      if text_changed then text_changed(text) end
    end,
    on_accepted = function(text)
      if spec.on_entry_activated then spec.on_entry_activated(text) end
      if spec.on_accepted then spec.on_accepted(text) end
    end,
    on_apply = function(text) if spec.on_apply then spec.on_apply(text) end end,
  })
  local node = widgets.box { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = W, height = H, field }
  local ends = ui.Row { gap = 6, align = "center",
    anchors = { right = true, right_margin = password and 44 or 14, vertical_center = true } }
  handle = { node = node, input = input, t = t }
  local attributes
  -- Pango's attributes on the text; set again, what the last ones changed goes back.
  local plain = {}
  local function dress(list)
    for prop, v in pairs(plain) do pcall(function() input[prop] = v end) end
    plain = {}
    attributes = list
    for k, v in pairs(list or {}) do
      local prop = ATTRIBUTES[k] or k
      if prop == "font_size" and k == "size" and type(v) == "number" and v > 200 then v = v / 1024 end
      pcall(function() plain[prop] = input[prop] input[prop] = v end)
    end
  end
  dress(spec.attributes)
  function handle.get_attributes() return attributes end
  function handle.set_attributes(list) dress(list) end
  -- Set again: the field's own settings told at once.
  local SETTING = { max_length = function(v) return v end, show_apply_button = function(v) return v end,
    input_purpose = function(v) return validator or PURPOSE[v] end }
  for _, field in ipairs { "max_length", "activates_default", "input_purpose", "show_apply_button",
    "enable_emoji_completion" } do
    handle["get_" .. field] = function() return opts[field] end
    handle["set_" .. field] = function(v)
      opts[field] = v
      if field == "show_apply_button" and v and ensure_apply then ensure_apply() end
      local told = SETTING[field]
      if told then ctl.configure(field == "input_purpose" and "validator" or field, told(v)) end
    end
  end
  function handle.get_input_hints() local out = {} for h in pairs(hints) do out[#out + 1] = h end table.sort(out) return out end
  function handle.set_input_hints(list) hints = {} for _, h in ipairs(list_of(list)) do hints[h] = true end end
  function handle.get_text_length() return t.length or 0 end
  --- Focus into the field with its text as it is, not selected.
  function handle.grab_focus_without_selecting() morf.focus.set(input, true) end
  function handle.grab_focus() morf.focus.set(input, true) if input.select_all then pcall(input.select_all, input) end end
  emoji_ready = false
  emoji_setup = function()
    if emoji_ready then return end
    emoji_ready = true
    local popup = require("lib.kit.archetypes.popup")
    local found, rev = {}, morf.signal(require("lib.kit.composites.rows").key(spec, "emoji"), 0)
    local revs = 0
    local slots = ui.Row { gap = 2 }
    local menu
    local function pick(i)
      local e = found[i]
      if not e then return end
      handle.set_text((t.text or ""):gsub(":[%w_]+$", function() return e.emoji end))
      menu.close()
    end
    for i = 1, 6 do
      ui.reparent(widgets.button { id = spec.id and (spec.id .. "-emoji-" .. i) or nil, height = 36,
        variant = "flat", accessible_name = function() rev:get() return found[i] and found[i].name or "" end,
        label = function() rev:get() return found[i] and found[i].emoji or "" end,
        visible = function() rev:get() return found[i] ~= nil end,
        on_clicked = function() pick(i) end }, slots)
    end
    menu = popup.make("popover", { content = slots, anchor = node, root = spec.root, focus_on_open = false,
      placement = "bottom" })
    function handle.complete_emoji(text)
      local word = tostring(text):match(":([%w_]+)$")
      found = {}
      if word and #word >= 2 then
        word = word:lower()
        for _, e in ipairs(require("lib.kit.composites.emoji_chooser").all()) do
          local hay = (e.name .. " " .. e.keywords):lower()
          if hay:find("%f[%w]" .. word) then found[#found + 1] = e end
          if #found == 6 then break end
        end
      end
      revs = revs + 1
      rev:set(revs)
      if #found > 0 then menu.open(node) else menu.close() end
    end
    handle.emoji_menu = menu
  end
  function handle.complete_emoji(text)
    emoji_setup()
    return handle.complete_emoji(text)
  end
  function handle.set_enable_emoji_completion(on)
    opts.enable_emoji_completion = on == true
  end
  function handle.can_apply() return t.can_apply == true end
  function handle.apply() ctl.send("apply") end
  function handle.text() return t.text end
  function handle.length() return t.length end
  function handle.set_text(s) input.text = s ctl.configure("text", s) end
  if pencil then
    ui.reparent(widgets.image { icon = "edit", pixel_size = 18, color = require("lib.kit.tokens").color("window_fg"),
      visible = function() return not t.focused and not handle.can_apply() end }, ends)
  end
  local apply_btn
  ensure_apply = function()
    if apply_btn then return end
    apply_btn = widgets.button { id = spec.id and (spec.id .. "-apply") or nil, icon = "check", width = 34, height = 34,
      variant = "suggested circular", accessible_name = "Apply",
      visible = function() return opts.show_apply_button and handle.can_apply() end,
      on_clicked = function() handle.apply() end }
    ui.reparent(apply_btn, ends)
  end
  if opts.show_apply_button then ensure_apply() end
  for _, n in ipairs(suffixes) do ui.reparent(n, ends) end
  ui.reparent(ends, node)
  local starts = ui.Row { gap = 6, align = "center", x = 14, anchors = { vertical_center = true } }
  for _, n in ipairs(prefixes) do ui.reparent(n, starts) end
  ui.reparent(starts, node)
  function handle.add_prefix(n) ui.reparent(n, starts) end
  function handle.add_suffix(n) ui.reparent(n, ends) end
  function handle.remove(n) ui.destroy(n, true) end
  return node, handle
end

return M
