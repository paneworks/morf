-- morf.animation.ticker: a handler called on every frame with the
-- milliseconds the frame moved, until it is stopped or fails.
--
--     MORF_SPEC_FILTER=motion_ticker_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [==[
  local ui = require("morf.ui")
  ui.Item { width = 100, height = 100 }
  local seen, ticker = {}, nil
  morf.ipc.start = function()
    seen = {}
    ticker = morf.animation.ticker(function(ms) seen[#seen + 1] = ms end)
  end
  morf.ipc.stop = function() return ticker:stop() end
  morf.ipc.active = function() return ticker:active() end
  morf.ipc.seen = function()
    local total = 0
    for _, ms in ipairs(seen) do total = total + ms end
    return #seen, total
  end
  morf.ipc.failing = function() ticker = morf.animation.ticker(function() error("boom") end) end
]==]

local function load()
  test.load { source = HOST, size = { 100, 100 } }
  test.settle(100)
end

test.it("calls its handler on every frame with the time the frame moved", function()
  load()
  test.ipc("start")
  test.advance(160)
  local frames, total = test.ipc("seen")
  test.truthy(frames >= 9 and frames <= 11, "frames: " .. frames)
  test.near(total, 160, 16)
  test.truthy(test.ipc("active"))
end)

test.it("stops when asked, and the frames stop with it", function()
  load()
  test.ipc("start")
  test.advance(32)
  test.eq(test.ipc("stop"), true)
  test.falsy(test.ipc("active"))
  test.eq(test.ipc("stop"), false)
  local frames = test.ipc("seen")
  test.advance(64)
  test.eq(test.ipc("seen"), frames)
  test.truthy(test.settle(1000) < 1000, "frames kept coming")
end)

test.it("a failing handler is reported and stopped", function()
  load()
  test.ipc("failing")
  test.advance(32)
  test.falsy(test.ipc("active"))
  test.eq(#test.logs("warn"), 1)
end)
