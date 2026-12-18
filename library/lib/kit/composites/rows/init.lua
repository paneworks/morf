-- What every boxed-list row is made of: its frame -- prefixes (a leading
-- icon or control among them), the title and the subtitle under it,
-- suffixes at its end -- and the press it is when it is activatable (the
-- Press skin `action_row` draws its wash and ring). The rows themselves are
-- the modules beside this one; `build(row, width)` makes a row from a spec
-- with `kind`, for a group or an expander row given specs.
--
-- What every row's spec can say (AdwPreferencesRow's and AdwActionRow's):
-- `title` and `subtitle` (values or bindings), `use_markup`,
-- `title_lines` and `subtitle_lines` (unset: one line, elided; 0: as many
-- as it takes; n: at most n), `title_selectable` and `subtitle_selectable`
-- (read-only text a pointer can select and copy), `icon`, `prefix` and
-- `suffix` (a node or a list of them), `body` (a node under the
-- subtitle), `use_underline`. A frame's handle: `set_title`,
-- `set_subtitle`, `title()`, `subtitle()`, `add_prefix`, `add_suffix`,
-- `remove`, `get_body`, `set_body`.
local ui = require("morf.ui")
local control = require("lib.kit.control")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local press = require("lib.kit.archetypes.press")
local has = press.has

local M = {}

M.PAD = 14
local serial = 0

function M.get(v) if type(v) == "function" then return v() end return v end

--- A unique key for one of a row's own signals.
function M.key(spec, what)
  serial = serial + 1
  return ("kit.composites.rows.%s.%s.%d"):format(what, tostring(spec.id or "anon"), serial)
end

function M.height_of(spec) return spec.height or (tokens.space("row_height") or 54) end

local function text_of(v) v = M.get(v) if v == nil then return "" end return tostring(v) end

-- A title or subtitle: a value of the row's own, or the caller's binding
-- until a value is set.
local function slot(spec, what, given)
  local own = morf.signal(M.key(spec, what), type(given) == "function" and "" or given)
  local bound = type(given) == "function" and given or nil
  local function read()
    local v = own:get()
    if bound then return text_of(bound()) end
    return text_of(v)
  end
  local function set(s) bound = nil own:set(s) end
  return read, set
end

-- A title's or subtitle's lines: one, elided, unless `n` says otherwise.
local function lines(props, n)
  if n == nil then props.elide = "right" return props end
  props.wrap = true
  if n > 0 then props.max_lines = n end
  return props
end

local function list_of(v)
  if v == nil then return {} end
  if type(v) == "table" and getmetatable(v) == nil and v[1] ~= nil then return v end
  return { v }
end

--- What `activatable_widget` does when the row is activated: called, or
--- its handle's `activate`, `toggle` or `click`.
function M.activate(widget)
  if type(widget) == "function" then return widget() end
  if type(widget) == "table" then
    local act = widget.activate or widget.toggle or widget.click
    if act then return act() end
  end
end

--- A row: `parts.lead` (a node before the titles, as an icon is),
--- `spec.prefix`, its titles, `parts.suffix` and `spec.suffix` at its end,
--- `parts.extra` nodes over it. A press when `parts.on_clicked` is given;
--- a plain item otherwise. Returns the node and the frame's handle.
function M.frame(spec, parts)
  local W = spec.width or 360
  local PAD = M.PAD
  -- How the titles are shown, each with a getter and a setter.
  local api = {}
  spec = require("lib.kit.props").settable(spec, { "use_underline", "use_markup", "title_selectable",
    "subtitle_selectable", "title_lines", "subtitle_lines" }, api)
  local G = M.get
  local raw_title, set_title = slot(spec, "title", spec.title)
  local sub, set_subtitle = slot(spec, "subtitle", spec.subtitle)
  -- AdwPreferencesRow's use_underline: `_x` marks a mnemonic, `__` is an underscore.
  local function title()
    if G(spec.use_underline) then return (raw_title():gsub("_(.)", "%1")) end
    return raw_title()
  end
  local lead = parts.lead
  if not lead and spec.icon then lead = widgets.image { icon = spec.icon, pixel_size = 20 } end
  local before, after = {}, {}
  if lead then before[1] = lead end
  for _, n in ipairs(list_of(spec.prefix)) do before[#before + 1] = n end
  if parts.suffix then after[1] = parts.suffix end
  for _, n in ipairs(list_of(spec.suffix)) do after[#after + 1] = n end
  local prefix, suffix
  if #before > 0 then
    prefix = ui.Row { x = PAD, gap = 12, align = "center", anchors = { vertical_center = true } }
    for _, n in ipairs(before) do ui.reparent(n, prefix) end
  end
  if #after > 0 then
    suffix = ui.Row { gap = 6, align = "center", anchors = { right = true, right_margin = PAD, vertical_center = true } }
    for _, n in ipairs(after) do ui.reparent(n, suffix) end
  end
  local ends_rev = (not prefix or not suffix) and morf.signal(M.key(spec, "ends"), 0) or nil
  local ends_n = 0
  local function lead_w()
    if not prefix then if ends_rev then ends_rev:get() end return 0 end
    local w = prefix.layout_width or 0
    return w > 0 and (w + 12) or 0
  end
  local function tail_w()
    if not suffix then if ends_rev then ends_rev:get() end return 0 end
    local w = suffix.layout_width or 0
    return w > 0 and (w + 12) or 0
  end
  local function tw() return math.max(1, (G(W) or 360) - 2 * PAD - lead_w() - tail_w()) end
  local column
  local body = spec.body
  if not parts.no_titles then
    local property = has(spec, "property")
    column = ui.Column { x = function() return PAD + lead_w() end, width = tw, gap = 2,
      anchors = { vertical_center = true } }
    require("lib.kit.props").fill(column, M.key(spec, "titles"), function()
      return { G(spec.use_markup), G(spec.title_selectable), G(spec.subtitle_selectable), G(spec.title_lines),
        G(spec.subtitle_lines), sub() ~= "" }
    end, function(v)
      local key = v[1] and "markup" or "text"
      local top, under
      local body_type = tokens.type("body") or {}
      local cap_type = tokens.type("caption") or {}
      if v[2] then
        top = ui.TextInput { text = title, read_only = true, width = tw, height = property and 18 or 22,
          font_family = property and (cap_type.family or body_type.family) or body_type.family,
          font_size = property and (cap_type.size or 12) or (body_type.size or 15),
          font_weight = property and (cap_type.weight or 400) or (body_type.weight or 400),
          vertical_alignment = "center",
          color = tokens.color("window_fg", property and 0.55 or 1) }
      else
        top = widgets.label(lines({ [key] = title, width = tw,
          variant = property and "caption dim" or nil }, v[4]))
      end
      if v[6] then
        if v[3] then
          under = ui.TextInput { text = sub, read_only = true, width = tw, height = 18,
            font_family = cap_type.family or body_type.family, font_size = cap_type.size or 12,
            font_weight = cap_type.weight or 400,
            vertical_alignment = "center",
            color = tokens.color("window_fg", 0.55) }
        else
          under = widgets.label(lines({ [key] = sub, width = tw,
            variant = not property and "caption dim" or nil }, v[5]))
        end
      end
      local out = { top }
      if under then out[#out + 1] = under end
      if body then
        out[#out + 1] = ui.Item { width = 1, height = 4 }
        out[#out + 1] = body
      end
      return out
    end, { keep = function(n) return n == body end })
  end
  local H = spec.height or function()
    local base = tokens.space("row_height") or 54
    if sub() ~= "" then base = math.max(base, 54) end
    local col_h = column and (column.layout_height or 0) + 20 or 0
    if ends_rev and (not prefix or not suffix) then ends_rev:get() end
    local pre_h = prefix and ((prefix.layout_height or 0) + 12) or 12
    local suf_h = suffix and ((suffix.layout_height or 0) + 12) or 12
    return math.max(base, col_h, pre_h, suf_h)
  end
  local children = {}
  if prefix then children[#children + 1] = prefix end
  if column then children[#children + 1] = column end
  if suffix then children[#children + 1] = suffix end
  for _, extra in ipairs(parts.extra or {}) do children[#children + 1] = extra end
  local node
  if parts.on_clicked then
    local listed = morf.signal(M.key(spec, "listed"), false)
    node = (control.make("Press", "action_row", { widget = "action_row", id = spec.id, width = W, height = H,
      x = spec.x, y = spec.y, anchors = spec.anchors,
      cursor = "pointer", on_clicked = parts.on_clicked,
      listed = function() return listed:get() end,
      accessible_name = spec.accessible_name or title },
      { children = children }))
    press.listed[node] = function(on) listed:set(on == true) end
  else
    local props = { id = spec.id, width = W, height = H, accessible_role = "group",
      accessible_name = title, x = spec.x, y = spec.y, anchors = spec.anchors }
    for i, child in ipairs(children) do props[i] = child end
    node = ui.Item(props)
  end
  local frame = { node = node }
  for k, f in pairs(api) do frame[k] = f end
  frame.set_title, frame.set_subtitle, frame.title, frame.subtitle = set_title, set_subtitle, title, sub
  frame.get_title, frame.get_subtitle = raw_title, sub
  --- GtkWidget's activate on the row: a press on it, as a click.
  function frame.activate()
    if parts.on_clicked then return control.activate(node) end
  end
  function frame.add_prefix(n)
    if not prefix then
      prefix = ui.Row { x = PAD, gap = 12, align = "center", anchors = { vertical_center = true } }
      ui.reparent(prefix, node)
      if ends_rev then ends_n = ends_n + 1 ends_rev:set(ends_n) end
    end
    ui.reparent(n, prefix)
  end
  function frame.add_suffix(n)
    if not suffix then
      suffix = ui.Row { gap = 6, align = "center", anchors = { right = true, right_margin = PAD, vertical_center = true } }
      ui.reparent(suffix, node)
      if ends_rev then ends_n = ends_n + 1 ends_rev:set(ends_n) end
    end
    ui.reparent(n, suffix)
  end
  function frame.remove(n) ui.destroy(n, true) end
  function frame.get_body() return body end
  function frame.set_body(n)
    if body and body ~= n then ui.destroy(body, true) end
    body = n
    if n and column then ui.reparent(n, column) end
  end
  return node, frame
end

--- A boolean that is the caller's (a binding, `spec.active`) or the row's
--- own; setting it tells `spec.on_toggled(on)`.
function M.flag(spec, name)
  local own = morf.signal(M.key(spec, name), M.get(spec.active) == true)
  local function value()
    if type(spec.active) == "function" then return spec.active() == true end
    return own:get()
  end
  local function set(on)
    own:set(on)
    if spec.on_toggled then spec.on_toggled(on) end
  end
  return value, set
end

--- A row node from `row`: a node as it is, a spec with `kind` built at
--- `width`.
function M.build(row, width)
  if type(row) ~= "table" or not row.kind then return row end
  local s = {}
  for k, v in pairs(row) do s[k] = v end
  s.width = s.width or width
  return (require("lib.kit.composites")[row.kind](s))
end

return M
