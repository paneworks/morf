-- AdwEntryRow: the title over a text field, both in the row; `text`,
-- `placeholder`, `validator` (or `input_purpose`: `"number"`, `"digits"`,
-- `"email"`, `"url"`), `max_length`, `on_changed(text)`,
-- `on_entry_activated(text)` (Return; `on_accepted` too; with
-- `activates_default`, the open dialog's default widget after), and
-- `show_apply_button` with `on_apply(text)`: a button at its end once the
-- text differs from what was last applied, which Return presses too.
-- `prefix` and `suffix` (a node or a list, `suffix_width` px across)
-- sit at its ends. `widget` names the field ("entry"; a password entry
-- row says "password_entry"). A pencil at the end says it can be edited
-- while it is not. The handle: `node`, `input`, `t`,
-- `text()`, `length()`, `set_text(s)`, `apply()`.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local text_field = require("lib.kit.archetypes.text_field")

local PURPOSE = { number = "number", digits = "integer", email = "email", url = "url" }

local function list_of(v)
  if v == nil then return {} end
  if type(v) == "table" and getmetatable(v) == nil and v[1] ~= nil then return v end
  return { v }
end

return function(spec)
  spec = spec or {}
  local W, H = spec.width or 360, spec.height or 54
  local password = spec.widget == "password_entry"
  local prefixes, suffixes = list_of(spec.prefix), list_of(spec.suffix)
  local lead = #prefixes > 0 and (spec.prefix_width or 28) + 8 or 0
  local pencil = require("lib.kit.tokens").extra("entry_pencil") ~= false
  local tail = (#suffixes > 0 and (spec.suffix_width or 34) + 6 or 0) + (spec.show_apply_button and 40 or 0)
    + (pencil and 24 or 0)
  local field, input, t, ctl = text_field.make("entry_row", {
    id = spec.id and (spec.id .. "-entry") or nil, width = W, height = H, label = spec.title,
    inset = { 12 + lead, 24, (password and 44 or 12) + tail, 6 }, echo = password and "password" or nil,
    reveal = password or nil, text = spec.text, placeholder = spec.placeholder,
    validator = spec.validator or PURPOSE[spec.input_purpose or ""], max_length = spec.max_length,
    show_apply_button = spec.show_apply_button, accessible_name = spec.title,
    activates_default = spec.activates_default,
    on_edited = function(text) if spec.on_changed then spec.on_changed(text) end end,
    on_accepted = function(text)
      if spec.on_entry_activated then spec.on_entry_activated(text) end
      if spec.on_accepted then spec.on_accepted(text) end
    end,
    on_apply = function(text) if spec.on_apply then spec.on_apply(text) end end,
  })
  local node = widgets.box { id = spec.id, width = W, height = H, field }
  local ends = ui.Row { gap = 6, align = "center",
    anchors = { right = true, right_margin = password and 44 or 10, vertical_center = true } }
  local handle = { node = node, input = input, t = t }
  function handle.can_apply() return t.can_apply == true end
  function handle.apply() ctl.send("apply") end
  function handle.text() return t.text end
  function handle.length() return t.length end
  function handle.set_text(s) input.text = s ctl.configure("text", s) end
  if pencil then
    ui.reparent(widgets.image { icon = "edit", pixel_size = 18, color = require("lib.kit.tokens").color("window_fg"),
      visible = function() return not t.focused and not handle.can_apply() end }, ends)
  end
  if spec.show_apply_button then
    ui.reparent(widgets.button { id = spec.id and (spec.id .. "-apply") or nil, icon = "check", width = 34, height = 34,
      variant = "suggested circular", accessible_name = "Apply",
      visible = function() return handle.can_apply() end,
      on_clicked = function() handle.apply() end }, ends)
  end
  for _, n in ipairs(suffixes) do ui.reparent(n, ends) end
  ui.reparent(ends, node)
  if #prefixes > 0 then
    local starts = ui.Row { gap = 6, align = "center", x = 12, anchors = { vertical_center = true } }
    for _, n in ipairs(prefixes) do ui.reparent(n, starts) end
    ui.reparent(starts, node)
  end
  return node, handle
end
