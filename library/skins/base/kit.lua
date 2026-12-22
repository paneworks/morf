-- The base skin's kit maker: its drawings and motion verbs over a tokens
-- table, a kit (contract.lua) every package is made with. `make` options:
-- `variant`, `accent`, `reduced_motion`, `font`, `name`, `use` (false:
-- define without switching), `tokens`, `extend` (more `(S, theme, draw)`
-- files), `motion` (verbs over base's), `blend`, `names` (`M.named`), `P` (a
-- function giving the palette, for a host that owns the colours), `after`
-- (`(S, theme, draw)` files run last, past the disabled fade: a host's own
-- drawings, whole).
local morf = require("morf")
local tokens = require("skins.base.tokens")
local contract = require("lib.kit.contract")
local style = require("lib.kit.style")

local M = { tokens = tokens, VARIANTS = tokens.VARIANTS }

-- The drawings (draw/), the helpers first, the motion verbs after them.
local HELPERS = { "text", "containers" }
local LAZY_FILES = {
  display = { "image", "avatar", "spinner", "progress_bar", "level_bar", "separator", "status_page", "shortcut_label",
    "window_title", "button_content" },
  battery = { "battery" },
  press = { "Press" },
  range = { "Range" },
  plane = { "Plane" },
  selection = { "toggle_group", "view_switcher", "inline_view_switcher", "sidebar_list", "day_grid", "swatch_grid",
    "emoji_grid", "carousel_indicator_dots", "stack_switcher", "view_switcher_sidebar", "view_switcher_bar",
    "carousel_indicator_lines", "Selection" },
  popup = { "popup_motion", "popover_menu", "popover_menu_bar", "dropdown", "popover", "tooltip", "dialog",
    "about_dialog", "alert_dialog", "preferences_dialog", "shortcuts_dialog", "bottom_sheet", "toast",
    "notification", "Popup" },
  text_field = { "entry", "password_entry", "search_entry", "text_view", "editable_label", "entry_row", "TextField" },
  scroll = { "Scroll" },
  collection = { "list_view", "list_box", "grid_view", "flow_box", "column_view", "tree_expander", "Collection" },
  disclosure = { "expander", "expander_row", "revealer", "Disclosure" },
  drag = { "paned", "window_handle", "drag_source", "drop_target", "Drag" },
  navigation = { "navigation_view", "view_stack", "stack", "tab_view", "carousel", "Navigation" },
  shell = { "Shell", "application_window", "toolbar_view", "breakpoint_bin", "clamp", "navigation_split_view",
    "overlay_split_view", "multi_layout_view" },
  composites = { "action_row", "chip", "drop_zone", "floating_button", "accordion", "rating", "range_slider",
    "pin_input", "stepper", "menu_bar", "bar_chart" },
  canvas = { "Canvas", "node_graph", "whiteboard", "diagram", "map_view", "image_viewer", "chart_inspector",
    "timeline_track", "drawing_board" },
  dock = { "Dock", "document_tabs", "tool_windows", "shelf_dock", "tabbed_container" },
  ["desktop.panel"] = { "Panel", "shell_icon", "shell_button", "shell_switch" },
  ["desktop.app_dock"] = { "AppDock" },
  ["desktop.launcher"] = { "Launcher" },
  ["desktop.workspaces"] = { "Workspaces" },
  ["desktop.tray_item"] = { "TrayItem" },
  ["desktop.notification"] = { "Notification" },
  ["desktop.notification_list"] = { "NotificationList", "shell_card" },
  ["desktop.osd"] = { "Osd", "shell_slider" },
  ["desktop.quick_tile"] = { "QuickTile", "shell_tile", "shell_state_ink", "shell_tabs" },
  ["desktop.auth_form"] = { "AuthForm" },
  ["desktop.greeter"] = { "Greeter" },
  ["desktop.keyboard"] = { "Keyboard" },
  ["desktop.window_switcher"] = { "WindowSwitcher" },
  ["desktop.backdrop"] = { "Backdrop" },
  window = { "Window" },
}
-- The entries drawn by a table of slot functions rather than one function,
-- each shell archetype's among them.
local TABLES = { Canvas = true, Dock = true, Drag = true, TextField = true }
for _, file in ipairs { "collection", "shell", "window" } do
  for _, key in ipairs(LAZY_FILES[file]) do TABLES[key] = true end
end
for name in pairs(contract.shell.archetypes) do TABLES[name] = true end
local palette_seq = 0

--- `(variant, accent)` to a tokens table's palette in morf colours, with an
--- accent's colours (or the table's `finish`); high contrast keeps its own.
function M.palettes(tok)
  local converted = {}
  return function(variant, accent)
    local key = variant .. ":" .. (accent or "") .. ":" .. (tok.palette_key and tok.palette_key() or "")
    if not converted[key] then
      local src = assert(tok.palettes[variant], "unknown variant " .. tostring(variant))
      local out = {}
      for k, v in pairs(src) do out[k] = type(v) == "string" and morf.color(v) or v end
      if tok.finish then
        tok.finish(out, accent and style.accent_color(accent) or nil, style)
      elseif accent and variant ~= "high_contrast" then
        out.accent_bg = style.accent_color(accent)
        out.accent = style.rgba_to_standalone(out.accent_bg, out.dark)
        out.focus = out.dark and out.accent or out.accent_bg
      end
      converted[key] = out
    end
    return converted[key]
  end
end

--- A variant's palette of the default tokens (`M.palettes`).
M.palette = M.palettes(tokens)

-- A colour at `share` of its own opacity.
local function faint(c, share) return c:alpha((c.a or 1) * share) end

-- Each role in a palette without roles: a name, or a function of it.
local ROLES = {
  surface = "window_bg", surface_content = "view_bg", surface_side = "sidebar_bg", surface_raised = "card_bg",
  surface_float = "popover_bg", surface_top = "dialog_bg",
  surface_inverse = function(p) return p.tooltip_bg or (p.strong and p.window_fg or morf.color("#000000"):alpha(0.82)) end,
  ink = "window_fg", ink_dim = "dim_fg", ink_faint = function(p) return faint(p.window_fg, 0.5) end,
  ink_inverse = function() return morf.color("#ffffff") end,
  line = "border", line_strong = function(p) return faint(p.window_fg, 0.5) end,
  track = "track", knob = "knob", focus = "focus",
  accent_fill = "accent_bg", accent_ink = "accent_fg", accent_text = "accent",
  accent_soft = function(p) return p.accent_bg:alpha(0.25) end, accent_soft_ink = "accent",
  good = "success_bg", good_ink = "success_fg", good_text = "success",
  warn = "warning_bg", warn_ink = "warning_fg", warn_text = "warning",
  bad = "destructive_bg", bad_ink = "destructive_fg", bad_text = "destructive",
  info = "info_bg", info_ink = "accent_fg", info_text = "info",
  shade = "shade", scrim = function() return morf.color("#00000052") end,
}

-- Role `name` in palette `p` of a tokens table.
local function role_in(tok, p, name)
  local from = tok.palette_has_roles and name or ROLES[name]
  if type(from) == "function" then return from(p) end
  return p[from]
end

--- `palette` with each colour name in `names` holding its role's colour.
function M.named(palette, tok, names)
  local done = {}
  return function(variant, accent)
    local p = palette(variant, accent)
    if not done[p] then
      local out = {}
      for k, v in pairs(p) do out[k] = v end
      for name, role in pairs(names) do out[name] = role_in(tok, p, role) end
      done[p] = out
    end
    return done[p]
  end
end

--- The variant the style manager resolves (lib.kit.style).
function M.preferred() return style.variant() end

function M.make(options)
  options = options or {}
  local tok = options.tokens or tokens
  local palette = tok == tokens and M.palette or M.palettes(tok)
  if options.names and next(options.names) then palette = M.named(palette, tok, options.names) end
  local fixed = options.variant
  if fixed == "auto" or fixed == "" then fixed = nil end
  if fixed then palette(fixed) end
  local function accent() return options.accent or style.accent_asked() or tok.default_accent end
  local fixed_reduced = options.reduced_motion
  local theme = {
    variant = fixed,
    size = tok.size, font = options.font or tok.font, mono = tok.mono, icon_font = tok.icon_font,
    radius = tok.radius, PAD = tok.PAD, GAP = tok.GAP, type = tok.type, shape = tok.shape,
    control_height = tok.control_height, ease = tok.ease, duration = {}, extra = tok.extra or {},
    motion = {},
  }
  -- The durations and springs as the appearance's motion style bends them,
  -- refilled in place as it changes; `reduced_motion` fixes that one.
  local motion = require("lib.kit.motion")
  local function refill(into, from)
    for k in pairs(into) do into[k] = nil end
    for k, v in pairs(from) do into[k] = v end
  end
  motion.follow(theme, function(own, style)
    local reduced = fixed_reduced
    if reduced == nil then reduced = style.reduced end
    own.reduced = reduced
    refill(own.duration, tok.duration(reduced))
    local bent = { bounce = style.bounce, reduced = reduced }
    local timings = {}
    for k, v in pairs(tok.motion(reduced)) do
      timings[k] = type(v) == "table" and (v.kind == "spring" or v.stiffness) and motion.styled(v, bent) or v
    end
    refill(own.motion, timings)
  end)
  if options.P then
    theme.P = options.P
  else
    local function resolve() return palette(fixed or M.preferred(), accent()) end
    local current = resolve()
    palette_seq = palette_seq + 1
    local sig = morf.signal("kit.base.palette." .. palette_seq, current)
    morf.effect("kit.base.palette.sync." .. palette_seq, function()
      local next_p = resolve()
      if next_p ~= current then
        current = next_p
        sig:set(next_p)
      end
    end)
    theme.P = function() return sig:get() end
  end

  local S, draw = {}, {}
  draw.skins = S
  require("lib.kit.surface").attach(theme, draw)
  for _, file in ipairs(HELPERS) do require("skins.base.draw." .. file)(S, theme, draw) end
  require("lib.kit.motion").attach(theme, draw)
  -- Lazy-load each base draw module on first use while preserving stub identity.
  -- A table's stub keeps the slots a skin set on it and takes the rest
  -- from the base once loaded, also when a skin draws over it and keeps it.
  local loaded, real, stubs, file_of = {}, {}, {}, {}
  local function load_file(file)
    if loaded[file] then return end
    loaded[file] = true
    require("skins.base.draw." .. file)(real, theme, draw)
    for _, key in ipairs(LAZY_FILES[file]) do
      local stub = stubs[key]
      if S[key] == stub and type(stub) == "function" then
        S[key] = real[key]
      elseif type(stub) == "table" and type(real[key]) == "table" then
        for slot, fill in pairs(real[key]) do
          if rawget(stub, slot) == nil then rawset(stub, slot, fill) end
        end
      end
    end
  end
  for file, keys in pairs(LAZY_FILES) do
    for _, key in ipairs(keys) do
      local stub
      if TABLES[key] then
        stub = setmetatable({}, {
          __index = function(self, slot)
            load_file(file)
            return rawget(self, slot)
          end,
        })
      else
        stub = function(...)
          load_file(file)
          return real[key](...)
        end
      end
      stubs[key], S[key], file_of[key] = stub, stub, file
    end
  end
  for _, extend in ipairs(options.extend or {}) do extend(S, theme, draw) end
  -- Per shell archetype, the slots the skin's own files draw rather than
  -- the base's, read when first asked for.
  local drawn = setmetatable({}, { __index = function(self, name)
    local entry = contract.shell.archetypes[name]
    if not entry then return nil end
    local own, mine = {}, S[name]
    if mine == stubs[name] then load_file(file_of[name]) end
    local base = mine == stubs[name] and real[name] or {}
    if type(mine) == "table" then
      for slot, fill in pairs(mine) do own[slot] = base[slot] ~= fill or nil end
    elseif mine ~= nil then
      for _, slot in ipairs(entry.slots) do own[slot] = true end
    end
    rawset(self, name, own)
    return own
  end })
  -- Every press drawing fades when disabled, a boxed list's row too.
  local press = { "action_row" }
  for _, entry in ipairs(contract.widgets.archetypes.Press.widgets) do press[#press + 1] = entry.name end
  require("lib.kit.archetypes.press").fade(S, press, 0.5)
  for _, after in ipairs(options.after or {}) do after(S, theme, draw) end

  -- The contract's tokens: each colour and role a binding of the live palette.
  local colors, roles = {}, {}
  for _, name in ipairs(contract.tokens.colors) do
    colors[name] = function() return theme.P()[name] end
  end
  for _, name in ipairs(contract.tokens.roles) do
    roles[name] = function() return role_in(tok, theme.P(), name) end
  end
  local kit = {
    skins = S, draw = draw, theme = theme, variant = fixed or "auto", palette = palette, motion = draw.motion,
    tokens = { colors = colors, roles = roles, space = tok.space, type = tok.type, shape = tok.shape,
      motion = theme.motion, extra = theme.extra },
    blend = options.blend, drawn = drawn,
  }

  local name = options.name or "default"
  function kit.use(spread)
    local skin = require("lib.kit.skin")
    skin.define(name, { skins = kit.skins, motion = options.motion })
    skin.use(name, true, spread)
  end
  --- Registers an archetype written in Lua (lib.kit.archetype).
  kit.archetype = require("lib.kit.archetype").define
  if options.use ~= false then kit.use() end
  return kit
end

return M
