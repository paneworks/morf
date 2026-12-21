-- AdwViewSwitcherSidebar: a view stack's pages as a sidebar
-- (composites.sidebar), each page an item and a page with
-- `starts_section` opening a section under its `section_title`.
--
--     local node, side = widgets.view_switcher_sidebar { stack = nav, width = 240, height = 400,
--       mode = "sidebar", filter = function(item) return true end, placeholder = node,
--       prefix = node, suffix = node, on_activated = function(index) end }
--
-- The shown page is the chosen item and choosing one shows its page; an
-- item carries its page's title, icon, badge and visibility, and follows
-- the stack as pages come and go. `side.get_stack()` is the stack.
local sidebar = require("lib.kit.composites.sidebar").make
local widgets = require("lib.kit.widgets")
local props = require("lib.kit.props")

local M = {}

function M.make(spec)
  spec = spec or {}
  local selected_changed = props.handler(spec, "on_selected_changed", "on_changed")
  local stack = spec.stack
  local function sections_of()
    local out, current = {}, nil
    for _, page in ipairs(stack and stack.pages() or {}) do
      if page.starts_section or not current then
        current = widgets.sidebar_section { title = page.starts_section and page.section_title or nil }
        out[#out + 1] = current
      end
      local name = page.name
      current.items[#current.items + 1] = widgets.sidebar_item { key = name, title = page.title, icon_name = page.icon_name,
        use_underline = page.use_underline,
        badge = page.badge_number ~= nil and function()
          local p = stack.find_page(name)
          return p and p.badge_number or nil
        end or nil,
        visible = function() local p = stack.find_page(name) return p == nil or p.visible ~= false end }
    end
    return out
  end
  -- The stack set again: a revision what follows it reads.
  local stacks = 0
  local stack_rev = morf.signal("kit.view_switcher_sidebar.stack." .. tostring(spec), 0)
  local full = {}
  for k, v in pairs(spec) do full[k] = v end
  full.stack = nil
  full.toggle = spec.toggle == true
  full.sections = sections_of()
  full.current = function() stack_rev:get() return stack and stack.t.current or nil end
  full.on_selected_changed = function(key)
    if stack and stack.t.current ~= key then stack.go(key) end
    if selected_changed then selected_changed(key) end
  end
  local index_of_key = function(key, side)
    for i, item in ipairs(side.items()) do if item.key == key then return i end end
    return 0
  end
  local node, side
  full.on_activated = function(key)
    if stack and stack.t.current ~= key then stack.go(key) end
    if spec.on_activated then spec.on_activated(index_of_key(key, side)) end
  end
  node, side = sidebar(full)
  -- Pages added, taken away or retitled, or another stack: the sections again.
  local shape
  morf.effect("kit.view_switcher_sidebar." .. tostring(node), function()
    stack_rev:get()
    local words = { tostring(stack) }
    for _, p in ipairs(stack and stack.pages() or {}) do
      words[#words + 1] = table.concat({ p.name, tostring(p.title), tostring(p.icon_name),
        tostring(p.starts_section), tostring(p.section_title), tostring(p.use_underline) }, "\1")
    end
    local now = table.concat(words, "\0")
    if shape ~= nil and now ~= shape then
      local fresh = sections_of()
      local old = side.get_sections()
      for i = #old, 1, -1 do old[i] = nil end
      for i, s in ipairs(fresh) do old[i] = s end
      side.relayout()
    end
    shape = now
  end, { owner = node })
  function side.get_stack() return stack end
  function side.set_stack(s)
    stack = s
    stacks = stacks + 1
    stack_rev:set(stacks)
  end
  return node, side
end

return M
