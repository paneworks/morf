-- Animation setters and a spring's value at any time, a swipe tracker's
-- properties and swipeable, the style manager's accent colour and display,
-- an avatar drawn again as a picture, a CSS class bound to a state.
--
--     MORF_SPEC_FILTER=kit_api_misc_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  package.loaded.kit = require("lib.kit.skins.default").make {}
  local w = require("lib.kit.widgets")
  local animation = require("lib.kit.animation")
  local swipe = require("lib.kit.swipe")
  local style = require("lib.kit.style")
  local state = morf.state { busy = false }
  local busy = w.bind_property_to_css_class(state, "busy", "destructive", { base = "flat" })
  local pad = ui.Rect { id = "pad", width = 200, height = 100 }
  local tracker = swipe.track(pad, { snap_points = { 0, 1 }, progress = function() return 0 end, distance = 200 })
  local pic = w.avatar_texture({ text = "Ada Lovelace", size = 32 }, 2)
  pic.id = "pic"
  ui.Item { width = 400, height = 300, pad, ui.Item { y = 120, pic } }
  morf.ipc.spring = function()
    local s = animation.spring { value_from = 0, value_to = 100, spring_params = animation.spring_params(1, 1, 400) }
    local p = animation.spring_params_full(2 * math.sqrt(400), 1, 400)
    return s.calculate_value(0), math.floor(s.calculate_value(2000) + 0.5), s.calculate_velocity(0), p.get_damping_ratio()
  end
  morf.ipc.timed = function()
    local t = animation.timed { value_from = 0, value_to = 1, duration = 100, follow_enable_animations_setting = false }
    t.set_duration(300)
    return t.get_duration(), t.estimated_duration(), t.get_follow_enable_animations_setting()
  end
  morf.ipc.swipe = function()
    tracker.set_reversed(true) tracker.set_enabled(false)
    local area = tracker.get_swipeable().get_swipe_area("forward", true)
    return tracker.get_reversed(), tracker.get_enabled(), area.width, tracker.get_swipeable().get_cancel_progress()
  end
  morf.ipc.style = function()
    return style.accent_color_rgba() ~= nil, type(style.display()), style.get_default() == style
  end
  morf.ipc.css = function(on) if on ~= nil then state.busy = on end return busy.variant() end
  morf.ipc.unbind = function() busy.unbind() return busy.variant() end
  morf.ipc.pic = function() return pic.layout_width end
  local tabs = require("lib.kit.archetypes.tabs")
  local view_node, view = tabs.tab_view { width = 300, height = 100, tabs = { { title = "A" }, { title = "B" }, { title = "C" } } }
  ui.Item { y = 200, view_node }
  morf.ipc.reorder = function()
    local a = view.get_nth_page(1)
    view.reorder_last(a)
    local first = view.get_nth_page(1).title
    view.reorder_backward(a)
    return first, view.page_position(a)
  end
  morf.ipc.setters = function()
    local adaptive = require("lib.kit.archetypes.adaptive")
    local b = adaptive.breakpoint("max-width: 100px")
    b.add_settersv({ pad, pad }, { "opacity", "x" }, { 0.5, 7 })
    return #b.set, adaptive.condition_copy("max-width: 100px")
  end
]]

local function load() test.load { source = HOST, size = { 400, 300 } } test.settle(50) end

test.it("a spring is read at any time and its params by damping", function()
  load()
  local v0, v2, vel, ratio = test.ipc("spring")
  test.eq(v0, 0) test.eq(v2, 100) test.eq(vel, 0) test.near(ratio, 1, 0.001)
end)

test.it("an animation's properties set again, and it may ignore the animations setting", function()
  load()
  local d, est, follow = test.ipc("timed")
  test.eq(d, 300) test.eq(est, 300) test.eq(follow, false)
end)

test.it("a swipe tracker's properties and its swipeable", function()
  load()
  local reversed, enabled, width, cancel = test.ipc("swipe")
  test.eq(reversed, true) test.eq(enabled, false) test.eq(width, 200) test.eq(cancel, 0)
end)

test.it("the style manager's accent colour and display", function()
  load()
  local has, kind, same = test.ipc("style")
  test.truthy(has) test.eq(kind, "string") test.truthy(same)
end)

test.it("a tab view moves a page to its end and back a step; a breakpoint takes setters as lists", function()
  load()
  local first, pos = test.ipc("reorder")
  test.eq(first, "B") test.eq(pos, 2)
  local n, cond = test.ipc("setters")
  test.eq(n, 2) test.eq(cond, "max-width: 100px")
end)

test.it("a css class follows its state until unbound; an avatar draws again at a scale", function()
  load()
  test.eq(test.ipc("css"), "flat")
  test.eq(test.ipc("css", true), "flat destructive")
  test.eq(test.ipc("unbind"), "flat")
  test.eq(test.ipc("pic"), 64)
end)
