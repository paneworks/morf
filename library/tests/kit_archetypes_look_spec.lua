-- The archetypes are behaviour only: none names a colour or draws a
-- distance field; colours come from tokens, motion from the kit's verbs.
--
--     MORF_SPEC_FILTER=kit_archetypes_look_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [==[
  local ui = require("morf.ui")
  ui.Item { width = 10, height = 10 }
  morf.ipc.leaks = function(dir)
    local out, files = {}, morf.fs.glob(dir .. "/*.lua")
    for _, path in ipairs(files) do
      local text, n = morf.fs.read(path) or "", 0
      -- Line by line only where the file holds a suspect at all.
      if text:find("#%x%x%x") or text:find("ui%.Sdf") then
        for line in text:gmatch("[^\n]*") do
          n = n + 1
          local code = line:gsub("%-%-.*$", "")
          if code:match("#%x%x%x%x%x%x") or code:match("#%x%x%x[\"']") or code:match("ui%.Sdf") then
            out[#out + 1] = path:match("[^/]+$") .. ":" .. n
          end
        end
      end
    end
    return table.concat(out, ", "), #files
  end
]==]

test.it("keeps every colour and distance field out of the archetypes", function()
  test.load { source = HOST, size = { 10, 10 } }
  test.settle(10)
  local dir = morf.fs.expand and morf.fs.expand("library/lib/kit/archetypes") or "library/lib/kit/archetypes"
  local leaks, files = test.ipc("leaks", dir)
  test.eq(files > 10, true)
  test.eq(leaks, "")
end)
