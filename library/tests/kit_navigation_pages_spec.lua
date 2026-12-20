-- Navigation by libadwaita's names: a navigation view's pages with tags,
-- titles and can_pop, popped by Escape, a call, or to a tag, replaced, and
-- asked for the next page; a header bar's back button and title following
-- it; a view stack's page metadata driving a view switcher, its policy and
-- badges, and a switcher bar's reveal.
--
--     MORF_SPEC_FILTER=kit_navigation_pages_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local kit = require("lib.kit.skins.default").make {}
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local navigation = require("lib.kit.archetypes.navigation")
  local log = {}
  local function button(id) return function() return w.button { id = id, width = 100, height = 30, label = id } end end
  local nav_node, nav = w.navigation_view { id = "nav", y = 50, width = 400, height = 200, current = "home",
    pages = {
      home = navigation.page { title = "Home", child = button("home-button") },
      wifi = navigation.page { title = "Wi-Fi", child = button("wifi-button") },
      pin = navigation.page { title = "Enter PIN", can_pop = false, child = button("pin-button") },
      details = button("details-button"),
    },
    get_next_page = function() return "details" end,
    on_pushed = function(tag) log[#log + 1] = "pushed:" .. tag end,
    on_popped = function(tag) log[#log + 1] = "popped:" .. tag end,
    on_replaced = function() log[#log + 1] = "replaced" end }
  local header = w.header_bar { id = "hb", width = 400, height = 46, navigation = nav }
  local badge = morf.signal("spec.badge", 3)
  local stack_node, stack = w.view_stack { id = "stack", y = 300, width = 400, height = 100, current = "mail",
    pages = {
      mail = navigation.page { title = "Mail", icon_name = "mail", badge_number = function() return badge:get() end,
        child = button("mail-page") },
      calendar = navigation.page { title = "Calendar", icon_name = "event", needs_attention = true,
        child = button("calendar-page") },
      secret = navigation.page { title = "Secret", visible = false, child = button("secret-page") },
    }, order = { "mail", "calendar", "secret" } }
  local revealed = morf.signal("spec.reveal", true)
  local switcher = w.view_switcher { id = "switcher", y = 420, stack = stack, policy = "wide",
    item_id = function(i) return "view-" .. i end }
  local bar = w.view_switcher_bar { id = "bar", y = 480, stack = stack, reveal = function() return revealed:get() end }
  ui.Item { width = 400, height = 600, header, nav_node, stack_node, switcher, bar,
    shortcuts = { ["Escape"] = function() log[#log + 1] = "escape" end } }
  morf.ipc.push = function(tag) nav.push(tag) end
  morf.ipc.state = function() return nav.t.current, nav.t.title, nav.t.can_pop, #nav.navigation_stack() end
  morf.ipc.log = function() local s = table.concat(log, ",") log = {} return s end
  morf.ipc.pop_to = function(tag) nav.pop_to_tag(tag) end
  morf.ipc.replace = function(a, b) nav.replace_with_tags { a, b } end
  morf.ipc.pages = function()
    local v, p = nav.visible_page(), nav.previous_page()
    return v and v.title or "", p and p.title or "", nav.find_page("pin").can_pop, nav.find_page("nope") == nil
  end
  morf.ipc.pop = function() nav.pop() end
  morf.ipc.shown = function() return stack.t.current end
  morf.ipc.badge = function(n) badge:set(n) end
  morf.ipc.reveal = function(on) revealed:set(on) end
  local model = navigation.stack_pages(stack)
  morf.ipc.model = function() return model.n_items(), model.is_selected(1), model.select_item(2), stack.t.current end
]]

local function load() test.load { source = HOST, size = { 400, 600 } } test.settle(100) end

-- Tab until focus is on `id`, inside the navigation view.
local function focus(id)
  for _ = 1, 12 do
    for _, n in ipairs(test.nodes()) do if n.focused and n.id == id then return end end
    test.key("Tab") test.settle(10)
  end
end

test.it("pages carry titles and pushing and popping says which", function()
  load()
  local current, title, can_pop, depth = test.ipc("state")
  test.eq(current, "home") test.eq(title, "Home") test.eq(can_pop, false) test.eq(depth, 1)
  test.ipc("push", "wifi") test.settle(400)
  current, title, can_pop, depth = test.ipc("state")
  test.eq(title, "Wi-Fi") test.eq(can_pop, true) test.eq(depth, 2)
  test.eq(test.ipc("log"), "pushed:wifi")
  local visible, previous, pin_pops, missing = test.ipc("pages")
  test.eq(visible, "Wi-Fi") test.eq(previous, "Home") test.eq(pin_pops, false) test.truthy(missing)
  focus("wifi-button")
  test.key("Escape") test.settle(400)
  test.eq((test.ipc("state")), "home")
  test.eq(test.ipc("log"), "popped:wifi")
end)

test.it("a page that cannot pop keeps Escape and the back button but not a call", function()
  load()
  test.ipc("push", "pin") test.settle(400)
  test.falsy(test.get("hb-back").visible)
  focus("pin-button")
  test.key("Escape") test.settle(400)
  test.eq((test.ipc("state")), "pin")
  test.ipc("pop") test.settle(400)
  test.eq((test.ipc("state")), "home")
end)

test.it("the header bar's back button and title follow the page", function()
  load()
  test.falsy(test.get("hb-back").visible)
  test.eq(test.get("hb-title").text or test.text_of(test.get("hb-title")), "Home")
  test.ipc("push", "wifi") test.settle(400)
  test.truthy(test.get("hb-back").visible)
  test.contains(test.text_of(test.get("hb-title")), "Wi-Fi")
  local b = test.get("hb-back")
  test.click(b.x + b.width / 2, b.y + b.height / 2) test.settle(400)
  test.eq((test.ipc("state")), "home")
end)

test.it("pop_to_tag pops several pages and replace swaps the stack", function()
  load()
  test.ipc("push", "wifi") test.ipc("push", "details") test.settle(400)
  test.ipc("log")
  test.ipc("pop_to", "home") test.settle(400)
  test.eq(test.ipc("log"), "popped:details,popped:wifi")
  test.ipc("replace", "wifi", "details") test.settle(400)
  local current, _, _, depth = test.ipc("state")
  test.eq(current, "details") test.eq(depth, 2)
  test.eq(test.ipc("log"), "replaced")
end)

test.it("Alt+Right pushes the page get_next_page names", function()
  load()
  focus("home-button")
  test.key("Right", { "alt" }) test.settle(400)
  test.eq((test.ipc("state")), "details")
end)

test.it("a view switcher shows a stack's visible pages with their badges", function()
  load()
  test.eq(test.ipc("shown"), "mail")
  test.truthy(test.find("view-1")) test.truthy(test.find("view-2"))
  test.falsy(test.find("view-3"), "a hidden page has no entry")
  test.contains(test.text_of(test.get("view-1")), "3")
  test.ipc("badge", 12) test.settle(50)
  test.contains(test.text_of(test.get("view-1")), "12")
  local v = test.get("view-2")
  test.click(v.x + v.width / 2, v.y + v.height / 2) test.settle(400)
  test.eq(test.ipc("shown"), "calendar")
end)

test.it("Ctrl+Tab cycles a view stack and its pages are a selection model", function()
  load()
  focus("mail-page")
  test.key("Tab", { "ctrl" }) test.settle(400)
  test.eq(test.ipc("shown"), "calendar")
  test.key("Tab", { "ctrl" }) test.settle(400)
  test.eq(test.ipc("shown"), "calendar", "the hidden page after it is skipped, and it does not wrap")
  test.key("Tab", { "ctrl", "shift" }) test.settle(400)
  test.eq(test.ipc("shown"), "mail")
  local count, first, chose, now = test.ipc("model")
  test.eq(count, 3) test.truthy(first) test.truthy(chose) test.eq(now, "calendar")
end)

test.it("Escape pops only a navigation view, and goes on from a view stack", function()
  load()
  focus("mail-page")
  test.ipc("log")
  test.key("Escape") test.settle(100)
  test.eq(test.ipc("log"), "escape")
  test.eq(test.ipc("shown"), "mail")
end)

test.it("a switcher bar shows only while it is revealed", function()
  load()
  test.truthy(test.get("bar").visible)
  test.ipc("reveal", false) test.settle(50)
  test.falsy(test.get("bar").visible)
end)

local TRANSITIONS = [[
  local ui = require("morf.ui")
  local kit = require("lib.kit.skins.default").make {}
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local navigation = require("lib.kit.archetypes.navigation")
  local log = {}
  local function note(s) return function() log[#log + 1] = s end end
  local function button(id) return function() return w.button { id = id, width = 100, height = 30, label = id } end end
  local function page(tag, title)
    return navigation.page { title = title, child = button(tag .. "-button"), on_showing = note("showing:" .. tag),
      on_shown = note("shown:" .. tag), on_hiding = note("hiding:" .. tag), on_hidden = note("hidden:" .. tag) }
  end
  local animate = morf.signal("spec.animate", true)
  local nav_node, nav = w.navigation_view { id = "nav", width = 400, height = 200, current = "home",
    animate_transitions = function() return animate:get() end, pop_on_escape = false,
    pages = { home = page("home", "Home"), wifi = page("wifi", "Wi-Fi") } }
  local fade = morf.signal("spec.fade", false)
  local stack_node, stack = w.view_stack { id = "stack", y = 250, width = 400, height = 100, current = "a",
    enable_transitions = function() return fade:get() end, transition_duration = 300,
    pages = { a = navigation.page { title = "A", child = button("a-page") },
      b = navigation.page { title = "B", child = button("b-page") } }, order = { "a", "b" } }
  ui.Item { width = 400, height = 400, nav_node, stack_node }
  morf.ipc.push = function(tag) nav.push(tag) end
  morf.ipc.tag = function() return nav.visible_page_tag() end
  morf.ipc.log = function() local s = table.concat(log, ",") log = {} return s end
  morf.ipc.animate = function(on) animate:set(on) end
  morf.ipc.fade = function(on) fade:set(on) end
  morf.ipc.go = function(name) stack.go(name) end
  morf.ipc.stack = function() return stack.visible_child_name(), stack.transition_running() end
]]

test.it("a navigation view's pages say when they show and hide; transitions follow their settings", function()
  test.load { source = TRANSITIONS, size = { 400, 400 } } test.settle(100)
  test.ipc("log")
  test.ipc("push", "wifi") test.advance(30)
  test.eq(test.ipc("log"), "hiding:home,showing:wifi", "sliding, the new page is not shown yet")
  test.settle(500)
  test.eq(test.ipc("log"), "shown:wifi,hidden:home")
  test.eq(test.ipc("tag"), "wifi")
  test.key("Escape") test.settle(300)
  test.eq(test.ipc("tag"), "wifi", "pop_on_escape = false leaves Escape alone")
  test.ipc("animate", false)
  test.click("wifi-button") test.ipc("log")
  test.ipc("push", "home")
  test.eq(test.ipc("log"), "hiding:wifi,showing:home,shown:home,hidden:wifi", "without animation it is at once")
end)

test.it("a view stack cuts while its transitions are off, else the skin moves it", function()
  test.load { source = TRANSITIONS, size = { 400, 400 } } test.settle(100)
  test.ipc("go", "b")
  local name, running = test.ipc("stack")
  test.eq(name, "b") test.falsy(running, "enable_transitions = false cuts")
  test.truthy(test.find { id = "b-page", visible = true }) test.falsy(test.find { id = "a-page", visible = true })
  test.ipc("fade", true)
  test.ipc("go", "a") test.advance(100)
  name, running = test.ipc("stack")
  test.eq(name, "a") test.truthy(running, "the skin's swap runs")
  test.truthy(test.find { id = "b-page", visible = true }, "the old page fades out")
  test.settle(500)
  name, running = test.ipc("stack")
  test.falsy(running) test.falsy(test.find { id = "b-page", visible = true })
end)
