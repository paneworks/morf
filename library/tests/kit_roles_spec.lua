-- Colour roles (lib.kit.contract, `roles`): the default and adwaita kits
-- give every one, `lib.kit.tokens` reads a role or a vocabulary's name for
-- one, and the base skin's palette grows every role from a seed.
--
--     MORF_SPEC_FILTER=kit_roles_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [==[
  local contract = require("lib.kit.contract")
  local check = require("lib.kit.check")
  local tokens = require("lib.kit.tokens")
  local palette = require("skins.base.palette")
  local ui = require("morf.ui")
  ui.Item { width = 10, height = 10 }
  local function hex(c) return c:hex() end
  morf.ipc.problems = function(which)
    local kit = require("lib.kit.skins." .. which).make { use = false }
    return table.concat(check.kit(kit), "; ")
  end
  morf.ipc.summary = function()
    local s = check.summary(require("lib.kit.skins.default").make { use = false })
    return s.due, s.missing, s.api == contract.api
  end
  morf.ipc.read = function(which, name)
    package.loaded.kit = require("lib.kit.skins." .. which).make { variant = "light", use = false }
    return hex(tokens.color(name)()), hex(tokens.role(name == "ink" and "ink" or "accent_fill")())
  end
  morf.ipc.windows = function()
    local roles = {}
    for _, name in ipairs(contract.tokens.roles) do roles[name] = true end
    local bad = {}
    for _, name in ipairs(contract.tokens.colors) do
      local role = contract.vocabularies.windows.colors[name]
      if not roles[role] then bad[#bad + 1] = name end
    end
    return table.concat(bad, ",")
  end
  morf.ipc.base = function(dark, strong, seed)
    local r = palette { dark = dark, strong = strong, seed = seed ~= "" and seed or nil }
    local missing, low = {}, {}
    for _, name in ipairs(contract.tokens.roles) do if r[name] == nil then missing[#missing + 1] = name end end
    for _, ground in ipairs { "surface", "surface_content", "surface_side", "surface_raised", "surface_float",
      "surface_top" } do
      if r.ink:contrast(r[ground]) < 4.5 then low[#low + 1] = "ink/" .. ground end
      if r.ink_dim:contrast(r[ground]) < 3 then low[#low + 1] = "ink_dim/" .. ground end
    end
    for _, pair in ipairs { { "accent_ink", "accent_fill" }, { "accent_soft_ink", "accent_soft" },
      { "bad_ink", "bad" }, { "good_ink", "good" }, { "warn_ink", "warn" }, { "info_ink", "info" },
      { "ink_inverse", "surface_inverse" }, { "accent_text", "surface" }, { "bad_text", "surface" },
      { "good_text", "surface" }, { "warn_text", "surface" }, { "info_text", "surface" } } do
      if r[pair[1]]:contrast(r[pair[2]]) < 4.5 then low[#low + 1] = pair[1] .. "/" .. pair[2] end
    end
    return table.concat(missing, ","), table.concat(low, ","), hex(r.accent_fill), r.dark
  end
]==]

local function load() test.load { source = HOST, size = { 10, 10 } } test.settle(20) end

test.it("holds the default and adwaita kits to every role and space token", function()
  load()
  test.eq(test.ipc("problems", "default"), "")
  test.eq(test.ipc("problems", "adwaita"), "")
end)

test.it("sums what the contract holds a kit to, the default kit lacking none of it", function()
  load()
  test.eq({ test.ipc("summary") }, { 234, 0, true })
end)

test.it("maps every windows colour name onto a role", function()
  load()
  test.eq(test.ipc("windows"), "")
end)

test.it("reads a vocabulary's name as the kit gives it and a role through the kit", function()
  load()
  local headerbar = test.ipc("read", "adwaita", "headerbar_bg")
  test.eq(headerbar, "#ffffff")
  local ink, ink_role = test.ipc("read", "adwaita", "ink")
  test.eq(ink, ink_role)
end)

test.it("grows every role from a seed, legible in each scheme", function()
  load()
  for _, case in ipairs { { false, false }, { true, false }, { false, true }, { true, true } } do
    local missing, low, _, dark = test.ipc("base", case[1], case[2], "")
    test.eq(missing, "")
    test.eq(low, "")
    test.eq(dark, case[1])
  end
  local _, _, blue = test.ipc("base", false, false, "")
  local _, _, red = test.ipc("base", false, false, "#d0312d")
  test.eq(blue ~= red, true)
end)
