-- Every libadwaita property the kit gives a setter and a getter (the
-- classes and methods of library/tests/adwaita_classes.lua, made by the
-- kit's constructor for each), set to a value of its type and read back,
-- on the default and adwaita kits and on every shipped skin package. A
-- round trip that fails is listed in KNOWN with why: the spec fails on one
-- not listed, on more than LIMIT listed, and on a listed one that passes.
--
--     MORF_SPEC_FILTER=kit_adwaita_setget cargo test -p morf --test lua_specs

local test = morf.test

-- Round trips that fail, each with why. Lowered as they are fixed; never raised.
local KNOWN = {}
local LIMIT = 0

local HOST = [==[
  local ui = require("morf.ui")
  local which = morf.env("SETGET_KIT")
  local kind, id = which:match("^(%w+):(%w+)$")
  local packages = require("lib.kit.skin_package")
  local kit = kind == "kit" and require("lib.kit.skins." .. id).make {} or packages.make(id, { use = false })
  if kind ~= "kit" then kit.use() end
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local animation = require("lib.kit.animation")
  local adaptive = require("lib.kit.archetypes.adaptive")
  local navigation = require("lib.kit.archetypes.navigation")
  local adwaita = require("lib.kit.adwaita")
  local classes = require("adwaita_classes")
  local root = ui.Item { width = 900, height = 700 }
  local make = classes.maker(root)
  local function placed(node) ui.reparent(node, root) return node end

  -- Each property that holds one of the inventory's enumerations, by its
  -- name, and the members of each.
  local ENUMS = { centering_policy = "CenteringPolicy", top_bar_style = "ToolbarStyle",
    bottom_bar_style = "ToolbarStyle", unit = "LengthUnit", child_spacing_unit = "LengthUnit",
    line_spacing_unit = "LengthUnit", natural_line_length_unit = "LengthUnit", sidebar_width_unit = "LengthUnit",
    presentation_mode = "DialogPresentationMode", priority = "ToastPriority", button_style = "BannerButtonStyle",
    color_scheme = "ColorScheme", easing = "Easing", display_mode = "InlineViewSwitcherDisplayMode",
    justify = "JustifyMode", pack_direction = "PackDirection", wrap_policy = "WrapPolicy",
    policy = "ViewSwitcherPolicy", mode = "SidebarMode", response_appearance = "ResponseAppearance" }
  local MEMBERS = {}
  for prop, enum in pairs(ENUMS) do
    local api = adwaita.find("Adw" .. enum).api
    local module, field = api:match("^(.*)%.([%w_]+)$")
    MEMBERS[prop] = require(module)[field]
  end
  -- GTK's enumerations, which the inventory does not hold.
  MEMBERS.sidebar_position = { "start", "end" }
  MEMBERS.search_match_mode = { "exact", "substring", "prefix" }
  MEMBERS.update_policy = { "always", "if_valid" }
  MEMBERS.input_purpose = { "free_form", "digits", "email", "password" }
  MEMBERS.license_type = { "unknown", "custom", "gpl_3_0", "mit_x11" }
  MEMBERS["SplitButton.direction"] = { "down", "up" }
  MEMBERS["ShortcutsItem.direction"] = { "none", "ltr", "rtl" }

  -- What a property whose first value is nil holds, by its name.
  local KIND = {}
  for k, names in pairs {
    boolean = "alternate body_use_markup can_pop can_shrink clamp description_centered drag_motion_activate "
      .. "drop_preload enabled full_width heading_use_markup homogeneous indicator_activatable justify_last_line "
      .. "line_homogeneous loading needs_attention pin_sidebar prefer_wide_layout reverse show_back_button "
      .. "show_drag_handle show_enable_switch show_end_title_buttons show_initials show_start_title_buttons "
      .. "show_title subtitle_selectable title_selectable use_markup use_underline wrap_reverse",
    number = "badge_number child_spacing epsilon initial_velocity line_spacing max_sidebar_width "
      .. "min_sidebar_width natural_line_length repeat_count size subtitle_lines title_lines transition_duration",
    fraction = "align thumbnail_xalign thumbnail_yalign sidebar_width_fraction",
    widget = "activatable_widget banner bottom_bar child content custom_title default_widget end_action_widget "
      .. "extra_child focus header_suffix placeholder popover prefix sidebar start_action_widget suffix "
      .. "title_widget widget",
    paintable = "custom_image icon_paintable paintable",
    list = "artists designers developers documenters",
    menu = "menu_model secondary_menu",
  } do for name in names:gmatch("%S+") do KIND[name] = k end end
  KIND["ActionRow.body"] = "widget"

  -- Objects of the kit's making, by the property that takes one.
  local OBJECTS = {
    stack = function()
      local node, stack = w.view_stack { width = 100, height = 50, current = "b",
        pages = { b = navigation.page { title = "B", child = ui.Item {} } }, order = { "b" } }
      placed(node)
      return stack
    end,
    view = function()
      local node, view = w.tab_view { width = 100, height = 50, tabs = { { title = "B" } } }
      placed(node)
      return view
    end,
    carousel = function()
      local node, car = w.carousel { width = 100, height = 50, pages = { ui.Item {} } }
      placed(node)
      return car
    end,
    target = function() return animation.property_target(ui.Item {}, "opacity") end,
    spring_params = function() return animation.spring_params(0.5, 2, 300) end,
    adjustment = function()
      return { value = 5, lower = 0, upper = 20, step_increment = 2, page_increment = 4, page_size = 0 }
    end,
    scroll_params = function() return animation.spring_params(1, 1, 500) end,
    attributes = function() return { weight = 700 } end,
    input_hints = function() return { "no_spellcheck", "uppercase_words" } end,
    shortcuts = function() return { "control_tab", "alt_digits" } end,
    action_target_value = function() return "target" end,
    expression = function() return function(item) return "Item " .. tostring(item) end end,
    factory = function() return function() return ui.Item { width = 10, height = 10 } end end,
    filter = function() return function() return true end end,
  }
  OBJECTS.list_factory, OBJECTS.header_factory = OBJECTS.factory, OBJECTS.factory

  -- Objects to fill before their properties are set (each given the
  -- object's methods, and returning what it filled them with), and the
  -- values that need what was filled.
  local PREPARE = {
    ViewStack = function(call)
      call("add_titled", placed(ui.Item {}), "b", "B")
      call("add_titled", placed(ui.Item {}), "c", "C")
    end,
    MultiLayoutView = function(call)
      call("add_layout", adaptive.layout("one", function() return ui.Item {} end))
      call("add_layout", adaptive.layout("two", function() return ui.Item {} end))
    end,
    PreferencesDialog = function(call)
      local two = { name = "two", title = "Two", groups = {} }
      call("add", { name = "one", title = "One", groups = {} })
      call("add", two)
      return { page = two }
    end,
    TabView = function(call) call("append", ui.Item {}) call("append", ui.Item {}) end,
    ToggleGroup = function(call)
      call("add", w.toggle { name = "a", label = "A" })
      call("add", w.toggle { name = "b", label = "B" })
    end,
    Sidebar = function(call)
      call("append", w.sidebar_section { title = "S", items = { { title = "A" }, { title = "B" } } })
    end,
    ComboRow = function(call) call("set_model", { "a", "b", "c" }) end,
  }
  local VALUES = {
    ["ViewStack.visible_child"] = function(call) return call("get_child_by_name", "b") end,
    ["ViewStack.visible_child_name"] = "c",
    ["MultiLayoutView.layout"] = function(call) return call("get_layout_by_name", "two") end,
    ["MultiLayoutView.layout_name"] = "one",
    ["PreferencesDialog.visible_page"] = function(_, filled) return filled.page end,
    ["PreferencesDialog.visible_page_name"] = "two",
    ["TabView.selected_page"] = function(call) return call("get_nth_page", 2) end,
    ["ViewStackPages.selected_page"] = function(call) return call("get_item", 2) end,
    ["ToggleGroup.active"] = 1,
    ["ToggleGroup.active_name"] = "b",
    ["Sidebar.selected"] = 1,
    ["ComboRow.selected"] = 2,
    ["AlertDialog.close_response"] = "ok",
    ["AlertDialog.default_response"] = "ok",
    ["SpinRow.value"] = 7,
  }
  -- The arguments before the value, by class, property or both: what the
  -- property belongs to.
  local window
  local KEYED = {
    Window = function()
      window = window or require("lib.kit.app").window { title = "setget", width = 300, height = 200,
        build = function() return ui.Item {} end }
      return { window }
    end,
    ["MultiLayoutView.child"] = { "main" },
    response_appearance = { "ok" }, response_enabled = { "ok" }, response_label = { "ok" },
  }
  KEYED.ApplicationWindow = KEYED.Window
  local function keyed(name, prop)
    local k = KEYED[name .. "." .. prop] or KEYED[prop] or KEYED[name] or {}
    if type(k) == "function" then k = k() end
    return k
  end

  local function other(list, now)
    for _, v in ipairs(list) do if v ~= now then return v end end
  end
  local function value_for(name, prop, now, call, filled)
    local v = VALUES[name .. "." .. prop]
    if type(v) == "function" then return v(call, filled) end
    if v ~= nil then return v end
    local enum = MEMBERS[name .. "." .. prop] or MEMBERS[prop]
    if enum then return other(enum, now) end
    if OBJECTS[prop] then return OBJECTS[prop]() end
    local k = KIND[name .. "." .. prop] or KIND[prop] or type(now)
    if k == "boolean" then return not now end
    if k == "fraction" then return now == 0.4 and 0.6 or 0.4 end
    if k == "number" then return (now or 0) + 3 end
    if k == "widget" or k == "userdata" then return placed(ui.Item { width = 10, height = 10 }) end
    if k == "paintable" then return placed(w.spinner_paintable { size = 16 }) end
    if k == "list" then return { "Ada Lovelace", "Grace Hopper" } end
    if k == "menu" then return { { label = "One" }, { label = "Two" } } end
    if k == "table" then return {} end
    return "Set " .. prop
  end

  local function same(a, b)
    if rawequal(a, b) then return true end
    if type(a) == "number" and type(b) == "number" then return math.abs(a - b) < 1e-6 end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
  end
  local function shown(v)
    if type(v) == "string" then return string.format("%q", v) end
    if type(v) ~= "table" then return tostring(v) end
    local parts = {}
    for k, x in pairs(v) do parts[#parts + 1] = tostring(k) .. "=" .. (type(x) == "table" and "{...}" or tostring(x)) end
    table.sort(parts)
    return "{" .. table.concat(parts, ", ") .. "}"
  end

  -- Each case: a property of a class, its object's methods and the
  -- arguments before the value.
  local cases = {}
  local function finder(objs)
    return function(m)
      for i = 1, objs.n do
        local obj = objs[i]
        if type(obj) == "table" and type(obj[m]) == "function" then return obj[m] end
        if type(obj) == "userdata" then
          local kept = w.handle(obj)
          if kept and type(kept[m]) == "function" then return kept[m] end
          local ok, v = pcall(function() return obj[m] end)
          if ok and type(v) == "function" then return v end
        end
      end
    end
  end
  local failed_to_make = {}
  for _, entry in ipairs(classes.classes()) do
    local name, row = entry[1], entry[2]
    local made = table.pack(pcall(make, name, row))
    if not made[1] then
      failed_to_make[#failed_to_make + 1] = name .. ": " .. tostring(made[2])
    else
      local find = finder(table.pack(table.unpack(made, 2, made.n)))
      local function call(m, ...) return find(m)(...) end
      local prepared, filled = pcall(PREPARE[name] or function() end, call)
      if not prepared then failed_to_make[#failed_to_make + 1] = name .. " (filling it): " .. tostring(filled) end
      local has = {}
      for _, m in ipairs(classes.METHODS[name]) do has[m] = true end
      for _, m in ipairs(classes.METHODS[name]) do
        local prop = m:match("^set_(.+)$")
        if prop and has["get_" .. prop] then
          cases[#cases + 1] = { name = name, prop = prop, find = find, call = call, args = keyed(name, prop),
            filled = prepared and filled or {} }
        end
      end
    end
  end

  -- Classes made without what they hold, which a setter gives later.
  local BARE = {
    NavigationSplitView = function() return w.navigation_split_view { width = 300, height = 200 } end,
    OverlaySplitView = function() return w.overlay_split_view { width = 300, height = 200 } end,
    ToastOverlay = function() return w.toast_overlay { width = 300, height = 200 } end,
  }
  for _, name in ipairs { "NavigationSplitView", "OverlaySplitView", "ToastOverlay" } do
    local node, made = BARE[name]()
    placed(node)
    local find = finder(table.pack(made, node))
    for _, m in ipairs(classes.METHODS[name]) do
      local prop = m:match("^set_(.+)$")
      if prop and KIND[prop] == "widget" and find("get_" .. prop) then
        cases[#cases + 1] = { name = name .. " made bare", prop = prop, find = find, args = {}, filled = {},
          call = function(f, ...) return find(f)(...) end }
      end
    end
  end

  -- The forms a getter documents for what was set: a view stack's page
  -- record is made on each read, and is the page its name names.
  local NORMAL = { ["ViewStackPages.selected_page"] = function(page) return page and page.name end }
  local function read(case)
    local get = case.find("get_" .. case.prop)
    local ok, got = pcall(get, table.unpack(case.args))
    if not ok then return "get: " .. tostring(got) end
    local normal = NORMAL[case.name .. "." .. case.prop] or function(v) return v end
    if not same(normal(got), normal(case.want)) then return "set " .. shown(case.want) .. ", got " .. shown(got) end
    return "ok"
  end
  morf.ipc.cases = function() return #cases, table.concat(failed_to_make, "\n"), packages.refused(id) or "" end
  -- The value the case set last held before, given back before the next is set.
  local last
  local function restore()
    if not last then return end
    local case, now = last, last.before
    last = nil
    if now == nil then return end
    local with = { table.unpack(case.args) }
    with[#with + 1] = now
    pcall(case.find("set_" .. case.prop), table.unpack(with))
  end
  -- Sets case `i` and reads it back at once: its key, "ok" or what went
  -- wrong, and whether a read a frame later may still find the value.
  morf.ipc.set = function(i)
    restore()
    local case = cases[i]
    local key = case.name .. "." .. case.prop
    local set, get = case.find("set_" .. case.prop), case.find("get_" .. case.prop)
    if not (set and get) then return key, "no " .. (set and "getter" or "setter") end
    local ok, now = pcall(get, table.unpack(case.args))
    if not ok then return key, "get before set: " .. tostring(now) end
    local okv, want = pcall(value_for, case.name, case.prop, now, case.call, case.filled)
    if not okv then return key, "no value: " .. tostring(want) end
    if same(want, now) then return key, "no value: " .. shown(want) .. " is what it holds" end
    case.want, case.before, last = want, now, case
    local with = { table.unpack(case.args) }
    with[#with + 1] = want
    local oks, err = pcall(set, table.unpack(with))
    if not oks then return key, "set: " .. tostring(err) end
    local verdict = read(case)
    return key, verdict, verdict ~= "ok"
  end
  -- Reads case `i` back again, a frame after it was set.
  morf.ipc.again = function(i) return read(cases[i]) end
  return root
]==]

local function errors()
  local out = {}
  for _, line in ipairs(test.logs("warn")) do
    local text = tostring(line.message or line)
    if not text:match("^lint:") then out[#out + 1] = text end
  end
  test.clear_logs()
  return table.concat(out, "\n")
end

local KITS = { "kit:default", "kit:adwaita", "skin:base", "skin:adwaita", "skin:material", "skin:tsugumori", "skin:pixel" }
local failing, covered = {}, 0

for _, which in ipairs(KITS) do
  test.it("reads back what was set on " .. which, function()
    test.load { source = HOST, size = { 900, 700 }, env = { SETGET_KIT = which } }
    test.settle(30)
    local count, failed, refused = test.ipc("cases")
    test.eq(refused, "", which .. " was refused")
    test.eq(errors(), "", "errors logged while making them")
    local new, problems = {}, #test.problems()
    for i = 1, count do
      local key, verdict, again = test.ipc("set", i)
      if again then verdict = test.ipc("again", i) end
      local logged = errors()
      local now = test.problems()
      for p = problems + 1, #now do logged = logged .. (logged == "" and "" or "\n") .. tostring(now[p]) end
      problems = #now
      if logged ~= "" then verdict = (verdict == "ok" and "" or verdict .. "; ") .. "logged " .. logged end
      if verdict ~= "ok" then
        failing[key] = true
        if not KNOWN[key] then new[#new + 1] = key .. " -- " .. verdict end
      end
    end
    covered = math.max(covered, count)
    test.note(which .. ": " .. count .. " properties")
    test.eq(table.concat(new, "\n"), "", "round trips that fail and are not known")
    test.eq(failed, "", "classes the kit could not make or fill")
  end)
end

test.it("keeps KNOWN to what fails", function()
  local n, stale = 0, {}
  for key in pairs(KNOWN) do
    n = n + 1
    if not failing[key] then stale[#stale + 1] = key end
  end
  table.sort(stale)
  test.note(covered .. " properties covered, " .. n .. " known")
  test.truthy(n <= LIMIT, n .. " known round trips, more than " .. LIMIT)
  test.eq(table.concat(stale, " "), "", "known round trips that now pass")
end)
