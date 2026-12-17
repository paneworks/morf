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
local sidebar = require("lib.kit.composites.sidebar")
local widgets = require("lib.kit.widgets")

return function(spec)
  spec = spec or {}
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
  local full = {}
  for k, v in pairs(spec) do full[k] = v end
  full.stack = nil
  full.toggle = spec.toggle == true
  full.sections = sections_of()
  full.current = function() return stack and stack.t.current or nil end
  full.on_changed = function(key)
    if stack and stack.t.current ~= key then stack.go(key) end
    if spec.on_changed then spec.on_changed(key) end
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
  -- Pages added or taken away: the sections again.
  local count
  morf.effect("kit.view_switcher_sidebar." .. tostring(node), function()
    local n = #(stack and stack.pages() or {})
    if count ~= nil and n ~= count then
      local fresh = sections_of()
      local old = side.get_sections()
      for i = #old, 1, -1 do old[i] = nil end
      for i, s in ipairs(fresh) do old[i] = s end
      side.relayout()
    end
    count = n
  end, { owner = node })
  function side.get_stack() return stack end
  return node, side
end
