-- The widget gallery: every widget of the contract -- the archetypes',
-- the display widgets, the composites, the shell group and the editor
-- group -- drawn by the default (base) and adwaita kits and the shipped skin packages
-- from its sample (library/tests/gallery/<group>.lua), with every variant,
-- in each of the kit's three variants. A cell passes when everything
-- visible it draws stays inside it and nothing logs an error.
-- GALLERY="Press display" draws only those groups; GALLERY_SKIN=<id> only
-- that package (MORF_RUNTIME_PATH reaching it).
--
--     MORF_SPEC_FILTER=default_widgets_gallery_spec cargo test -p morf --test lua_specs
--     GALLERY=Canvas KIT_GALLERY_SNAPSHOTS=1 MORF_SPEC_FILTER=default_widgets_gallery_spec \
--       nixVulkan cargo test -p morf --test lua_specs

local test = morf.test
local function env(name) local v = morf.env(name) if v == false or v == "" then return nil end return v end
local SOURCE = [[
  local function env(name) local v = morf.env(name) if v == false or v == "" then return nil end return v end
  morf.surface.width, morf.surface.height = 1920, 1080
  local variant, skin = env("MORF_KIT_VARIANT") or "light", env("GALLERY_SKIN")
  local kit = skin and require("lib.kit.skin_package").make(skin, { variant = variant, use = false })
    or require("lib.kit.skins." .. (env("GALLERY_KIT") or "default")).make { variant = variant }
  if skin then kit.use() end
  package.loaded.kit = kit
]] .. require("gallery").SOURCE

--- Visible nodes inside a gallery cell that reach outside it.
local function spills()
  local by_handle = {}
  for _, node in ipairs(test.nodes()) do by_handle[node.handle] = node end
  local cell_of = {}
  local function owner(node)
    local current = node
    while current do
      if current.id and current.id:match("^gallery%-cell%-") then return current end
      current = current.parent and by_handle[current.parent]
    end
  end
  -- Only what draws counts: an Item that is rotated to carry a needle
  -- reports the box of its turned square, though nothing is drawn there.
  local DRAWS = { Rect = true, Path = true, Text = true, Image = true, Icon = true, Sdf = true }
  local out = {}
  for _, node in ipairs(test.nodes()) do
    if DRAWS[node.element] and node.visible and node.width > 0 and node.height > 0 then
      local cell = owner(node)
      if cell and node ~= cell then
        local slack = 3
        -- What shows of it: its box cut by every clipping ancestor; a
        -- turned drawing (or one under a turn) by where its centre is,
        -- since its box is the bounds of its turned square.
        local x0, y0, x1, y1 = node.x, node.y, node.x + node.width, node.y + node.height
        local turned = (node.rotation or 0) % 360 ~= 0
        local up = node.parent and by_handle[node.parent]
        while up and up ~= cell do
          if (up.rotation or 0) % 360 ~= 0 then turned = true end
          if up.clip then
            x0, y0 = math.max(x0, up.x), math.max(y0, up.y)
            x1, y1 = math.min(x1, up.x + up.width), math.min(y1, up.y + up.height)
          end
          up = up.parent and by_handle[up.parent]
        end
        if turned then
          local cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
          x0, y0, x1, y1 = cx, cy, cx, cy
        end
        if x1 > x0 + 0.5 and y1 > y0 + 0.5 or turned then
          node = { element = node.element, id = node.id, x = x0, y = y0, width = x1 - x0, height = y1 - y0 }
        else
          node = nil
        end
        if node and (node.x < cell.x - slack or node.y < cell.y - slack
          or node.x + node.width > cell.x + cell.width + slack
          or node.y + node.height > cell.y + cell.height + slack) then
          out[#out + 1] = ("%s: %s %s %.0fx%.0f at %.0f,%.0f"):format(cell.id:sub(14), node.element, node.id or "",
            node.width, node.height, node.x - cell.x, node.y - cell.y)
        end
      end
    end
  end
  return out
end

local KITS = env("GALLERY_SKIN") and { env("GALLERY_SKIN") } or { "default", "adwaita", "pixel", "tsugumori", "material" }
local OWN = { default = true, adwaita = true }
for _, kit in ipairs(KITS) do
for _, variant in ipairs { "light", "dark", "high_contrast" } do
  test.it(("the %s kit (%s) draws every contract widget inside its cell"):format(kit, variant), function()
    test.load { source = SOURCE, size = { 1920, 1080 },
      env = { MORF_KIT_VARIANT = variant, GALLERY = env("GALLERY") or "", GALLERY_KIT = OWN[kit] and kit or "",
        GALLERY_SKIN = not OWN[kit] and kit or "" } }
    test.settle(1500)
    test.eq(test.ipc("missing"), "", "widgets with no gallery sample")
    local problems = spills()
    test.eq(#problems, 0, table.concat(problems, "\n"))
    local errors = {}
    for _, e in ipairs(test.logs("error")) do errors[#errors + 1] = tostring(e.message or e.text or e) end
    test.eq(#errors, 0, "errors were logged:\n" .. table.concat(errors, "\n"))
    if env("KIT_GALLERY_SNAPSHOTS") then test.snapshot(("widgets-%s-%s.png"):format(kit, variant)) end
  end)
end
end
